//
//  ZHHMediaScrollView.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

// MARK: - 数据源协议

/// 数据源协议
public protocol ZHHMediaScrollViewDataSource: AnyObject {
    /// 返回内容总数
    func numberOfRows(in scrollView: ZHHMediaScrollView) -> Int

    /// 返回指定索引的 Cell
    func scrollView(_ scrollView: ZHHMediaScrollView, cellForRowAt index: Int) -> ZHHMediaScrollViewCell
}

// MARK: - 代理协议

/// 代理协议（继承 UIScrollViewDelegate）
///
/// 滚动事件请通过本协议接收；勿直接设置 `UIScrollView.delegate`（内部已占用）。
public protocol ZHHMediaScrollViewDelegate: UIScrollViewDelegate {
    /// Cell 即将显示（快速滑动时可能不会对所有索引回调）
    func scrollView(_ scrollView: ZHHMediaScrollView, willDisplay cell: ZHHMediaScrollViewCell, forRowAt index: Int)

    /// Cell 结束显示
    func scrollView(_ scrollView: ZHHMediaScrollView, didEndDisplaying cell: ZHHMediaScrollViewCell, forRowAt index: Int)

    /// 滚动结束后当前显示的 Cell（适合在这里开始播放）
    func scrollView(_ scrollView: ZHHMediaScrollView, didEndScrollingTo cell: ZHHMediaScrollViewCell, forRowAt index: Int)

    /// 移除 Cell 回调（须在此回调中删除对应 index 的数据）
    func scrollView(_ scrollView: ZHHMediaScrollView, didRemove cell: ZHHMediaScrollViewCell, forRowAt index: Int)
}

// MARK: - 代理默认实现

public extension ZHHMediaScrollViewDelegate {
    func scrollView(_ scrollView: ZHHMediaScrollView, willDisplay cell: ZHHMediaScrollViewCell, forRowAt index: Int) {}
    func scrollView(_ scrollView: ZHHMediaScrollView, didEndDisplaying cell: ZHHMediaScrollViewCell, forRowAt index: Int) {}
    func scrollView(_ scrollView: ZHHMediaScrollView, didEndScrollingTo cell: ZHHMediaScrollViewCell, forRowAt index: Int) {}
    func scrollView(_ scrollView: ZHHMediaScrollView, didRemove cell: ZHHMediaScrollViewCell, forRowAt index: Int) {}
}

// MARK: - Cell 注册类型

/// 用于注册 Cell 的类型
public enum CellRegistration {
    case nib(UINib, String)
    case `class`(ZHHMediaScrollViewCell.Type, String)
}

// MARK: - 主类

/// 竖向三槽翻页 ScrollView（抖音式上下翻页），支持 Cell 复用。
///
/// 职责：用 top / center / bottom 三个槽位模拟无限竖滑；长列表通过轮转槽位 + 钉回中间页实现。
/// 用法：设置 `dataSource` / `mediaDelegate`，`register` 后 `reloadData`；**禁止**直接改 `delegate`，滚动回调走 `mediaDelegate`。
/// 限制：仅竖向；不做横滑。
open class ZHHMediaScrollView: UIScrollView {

    // MARK: - 公开属性

    /// 数据源
    public weak var dataSource: ZHHMediaScrollViewDataSource?

    /// 业务代理（含 UIScrollViewDelegate 转发）；请勿设置 `delegate`
    public weak var mediaDelegate: ZHHMediaScrollViewDelegate?

    /// 默认显示的索引（首次 reloadData 时生效）
    public var defaultIndex: Int = 0

    /// 当前焦点页的数据行下标（对外只读；同模块 extension 可写）
    public internal(set) var currentIndex: Int = 0

    /// 当前焦点页的 Cell（对外只读；同模块 extension 可写）
    public internal(set) weak var currentCell: ZHHMediaScrollViewCell?

    /// 当前已挂载的槽位 Cell（top / center / bottom 中非空者，顺序固定）
    public var visibleCells: [ZHHMediaScrollViewCell] {
        slotTray.allCells
    }

    /// 总行数
    public var numberOfRows: Int {
        pager.totalCount
    }

    /// 内部占用 `UIScrollView.delegate`；请用 `mediaDelegate`。
    ///
    /// 析构时系统会把 delegate 置 nil，必须放行，否则对正在释放的 self 再建 weak 会 abort。
    open override weak var delegate: UIScrollViewDelegate? {
        get { super.delegate }
        set {
            guard let newValue else {
                super.delegate = nil
                return
            }
            if newValue !== self {
                assertionFailure("ZHHMediaScrollView 内部占用 delegate，请使用 mediaDelegate")
            }
            super.delegate = self
        }
    }

    // MARK: - 内部状态（跨 extension 文件共享，故非 private）

    /// 翻页状态（pendingIndex 引擎下标 + 阶段）
    var pager = PagerState()

    /// 三槽窗口（存储统一收敛到此处，`topCell` 等仅作便捷访问转发）
    var slotTray = SlotTray()

    /// 上槽（便捷访问，转发到 slotTray）
    var topCell: ZHHMediaScrollViewCell? {
        get { slotTray.topCell }
        set { slotTray.topCell = newValue }
    }
    /// 中槽（便捷访问，转发到 slotTray）
    var centerCell: ZHHMediaScrollViewCell? {
        get { slotTray.centerCell }
        set { slotTray.centerCell = newValue }
    }
    /// 下槽（便捷访问，转发到 slotTray）
    var bottomCell: ZHHMediaScrollViewCell? {
        get { slotTray.bottomCell }
        set { slotTray.bottomCell = newValue }
    }

    /// 是否已加载过数据
    var isLoaded: Bool = false

    /// 临时状态容器（复用 / 回调去重 / 待删页 / 拖动方向），访问方式不变
    var transient = TransientState()

    /// 当前正在更新的 Cell（用于复用判断）
    var updateCell: ZHHMediaScrollViewCell? {
        get { transient.updateCell }
        set { transient.updateCell = newValue }
    }
    /// 拖动起点 offset（判断上/下拉方向）
    var lastOffsetY: CGFloat {
        get { transient.lastOffsetY }
        set { transient.lastOffsetY = newValue }
    }
    /// 上次 willDisplay 的 Cell（去重）
    var lastWillDisplayCell: ZHHMediaScrollViewCell? {
        get { transient.lastWillDisplayCell }
        set { transient.lastWillDisplayCell = newValue }
    }
    /// 上次 didEndDisplaying 的 Cell（去重）
    var lastEndDisplayCell: ZHHMediaScrollViewCell? {
        get { transient.lastEndDisplayCell }
        set { transient.lastEndDisplayCell = newValue }
    }
    /// 即将移除的 Cell
    var willRemoveCell: ZHHMediaScrollViewCell? {
        get { transient.willRemoveCell }
        set { transient.willRemoveCell = newValue }
    }
    /// 即将移除的数据下标
    var willRemoveIndex: Int {
        get { transient.willRemoveIndex }
        set { transient.willRemoveIndex = newValue }
    }

    /// 已注册的 Nib（identifier → UINib）
    var cellNibs: [String: UINib] = [:]
    /// 已注册的 Class（identifier → Cell 类型）
    var cellClasses: [String: ZHHMediaScrollViewCell.Type] = [:]
    /// 复用池（数组栈，避免 Hashable 约束）
    var reusableCells: [String: [ZHHMediaScrollViewCell]] = [:]
    /// 已预加载过的复用标识
    var preloadedIdentifiers: Set<String> = []

    // MARK: - 计算属性

    /// 可视宽度
    var viewWidth: CGFloat { bounds.width }
    /// 可视高度（单页高度）
    var viewHeight: CGFloat { bounds.height }

    /// 焦点槽（currentCell 当前所在的槽；未加载时为 nil）
    var focusSlot: SlotTray.Slot? {
        guard let currentCell else { return nil }
        return slotTray.slot(of: currentCell)
    }

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    /// 配置翻页与指示条等基础行为
    private func setup() {
        super.delegate = self
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        backgroundColor = .clear
        isPagingEnabled = true
        scrollsToTop = false
        contentInsetAdjustmentBehavior = .never
    }

    // MARK: - 布局

    open override func layoutSubviews() {
        super.layoutSubviews()

        let w = viewWidth
        let h = viewHeight

        topCell?.frame = CGRect(x: 0, y: 0, width: w, height: h)
        centerCell?.frame = CGRect(x: 0, y: h, width: w, height: h)
        bottomCell?.frame = CGRect(x: 0, y: h * 2, width: w, height: h)

        // 宽高任一变化都重算 contentSize：高度变化（iPad 分屏 / 旋转）时也要更新，否则 offset 档位错乱
        let expectedHeight = h * CGFloat(max(1, min(pager.totalCount, ScrollMetrics.slotCount)))
        if contentSize.width != w || contentSize.height != expectedHeight {
            updateContentSizeIfNeeded()
            updateContentOffsetIfNeeded()
        }
    }

    /// 立即触发布局，保证槽位 frame 生效（Slots / Display 共用）
    func triggerLayout() {
        setNeedsLayout()
        layoutIfNeeded()
    }

    // MARK: - 公开方法：注册

    /// 使用 Nib 注册 Cell
    public func register(nib: UINib?, forCellReuseIdentifier identifier: String) {
        guard let nib = nib else { return }
        precondition(!identifier.isEmpty, "必须提供有效的复用标识符")
        clearRegistration(for: identifier)
        cellNibs[identifier] = nib
        reusableCells[identifier] = []
    }

    /// 使用 Class 注册 Cell
    public func register<T: ZHHMediaScrollViewCell>(_ cellClass: T.Type, forCellReuseIdentifier identifier: String) {
        precondition(!identifier.isEmpty, "必须提供有效的复用标识符")
        clearRegistration(for: identifier)
        cellClasses[identifier] = cellClass
        reusableCells[identifier] = []
        preloadCell(withIdentifier: identifier)
    }

    /// 获取可复用的 Cell
    public func dequeueReusableCell<T: ZHHMediaScrollViewCell>(withIdentifier identifier: String, for index: Int) -> T {
        let cellClass = cellClassFor(identifier: identifier)

        // 检查当前正在更新的 Cell 是否可以复用
        if let updating = updateCell, type(of: updating) == cellClass {
            let cell = updating
            updateCell = nil
            guard let typed = cell as? T else {
                preconditionFailure("dequeue 期望 \(T.self)，实际为 \(type(of: cell))，identifier=\(identifier)")
            }
            return typed
        }

        // 从复用池取
        let cell = dequeueReusableCell(withIdentifier: identifier)

        // 保存之前的 updateCell 到复用池
        if let old = updateCell {
            saveToReusablePool(old)
            updateCell = nil
        }

        guard let typed = cell as? T else {
            preconditionFailure("dequeue 期望 \(T.self)，实际为 \(type(of: cell))，identifier=\(identifier)")
        }
        return typed
    }

    // MARK: - 公开方法：数据

    /// 刷新数据
    public func reloadData() {
        pager.totalCount = fetchTotalCount()
        guard pager.totalCount > 0 else { return }

        // 仅首次加载校验 defaultIndex：二次刷新时已被消费为 0，无需重复校验
        if !isLoaded && (defaultIndex < 0 || defaultIndex >= pager.totalCount) {
            preconditionFailure("defaultIndex(\(defaultIndex)) 越界，有效范围 0..<\(pager.totalCount)")
        }

        // defaultIndex 只消费一次
        let targetIndex = defaultIndex
        defaultIndex = 0

        if isLoaded {
            // 二次刷新：重建槽并按当前焦点停稳
            createCellsIfNeeded()
            updateContentSizeIfNeeded()
            updateDisplayCell(isFirstLoad: false)
        } else {
            // 首次：写入焦点 / 引擎后再建槽与 offset
            isLoaded = true
            currentIndex = targetIndex
            pager.pendingIndex = targetIndex
            createCellsIfNeeded()
            updateContentSizeIfNeeded()
            updateContentOffsetIfNeeded()
            updateDisplayCell(isFirstLoad: true)
        }
    }

    /// 刷新并跳转到指定索引
    public func reloadData(at index: Int) {
        pager.totalCount = fetchTotalCount()
        guard pager.totalCount > 0 else { return }

        // 与 reloadData() / scrollToPage 保持一致：越界下标直接暴露，避免切到空槽显示空白
        precondition(index >= 0 && index < pager.totalCount, "reloadData(at:) 越界：index=\(index)，总数 \(pager.totalCount)")

        // 强制对齐对外焦点与引擎，再完整首刷一遍
        currentIndex = index
        pager.pendingIndex = index

        createCellsIfNeeded()
        updateContentSizeIfNeeded()
        updateContentOffsetIfNeeded()
        updateDisplayCell(isFirstLoad: true)
    }

    // MARK: - 公开方法：翻页

    /// 切换到指定索引（无动画）
    public func scrollToPage(at index: Int) {
        guard index >= 0 && index < pager.totalCount else { return }
        guard currentIndex != index else { return }
        guard pager.phase != .programmaticJump else { return }

        pager.phase = .programmaticJump
        pager.pendingIndex = index

        // ≥3 时按目标位置重铺槽
        if pager.totalCount >= 3 {
            let type: CellUpdateType = {
                if index == 0 { return .top }
                if index == pager.totalCount - 1 { return .bottom }
                return .center
            }()
            createCell(type: type, index: index)
        }

        updateDisplayCell(at: index)
        pager.phase = .idle
    }

    /// 切换到上一页（有动画）
    public func scrollToLastPage() {
        guard currentIndex > 0 else { return }
        guard pager.phase != .animatedPageTurn else { return }

        pager.pendingIndex = currentIndex - 1

        // 由当前焦点槽推出目标槽与 offset
        var cell: ZHHMediaScrollViewCell?
        var offsetY: CGFloat = 0
        if currentCell === centerCell {
            cell = topCell
            offsetY = 0
        } else if currentCell === bottomCell {
            cell = centerCell
            offsetY = viewHeight
        }

        if let c = cell, willRemoveCell == nil {
            notifyWillDisplay(cell: c, at: pager.pendingIndex)
            lastWillDisplayCell = nil
        }

        pager.phase = .animatedPageTurn
        setContentOffset(CGPoint(x: 0, y: offsetY), animated: true)
    }

    /// 切换到下一页（有动画）
    public func scrollToNextPage() {
        guard currentIndex < pager.totalCount - 1 else { return }
        guard pager.phase != .animatedPageTurn else { return }

        pager.pendingIndex = currentIndex + 1

        var cell: ZHHMediaScrollViewCell?
        var offsetY: CGFloat = 0
        if currentCell === topCell {
            cell = centerCell
            offsetY = viewHeight
        } else if currentCell === centerCell {
            cell = bottomCell
            offsetY = viewHeight * 2
        }

        if let c = cell, willRemoveCell == nil {
            notifyWillDisplay(cell: c, at: pager.pendingIndex)
            lastWillDisplayCell = nil
        }

        pager.phase = .animatedPageTurn
        setContentOffset(CGPoint(x: 0, y: offsetY), animated: true)
    }

    /// 移除当前页
    public func removeCurrentPage(animated: Bool) {
        willRemoveCell = currentCell
        willRemoveIndex = currentIndex

        if let cell = willRemoveCell {
            notifyDidEndDisplaying(cell: cell, at: willRemoveIndex)
        }

        // 有动画：先翻到邻页，停稳后再 handleRemovePage；无动画直接删
        if animated {
            if pager.totalCount == 1 {
                doRemoveCurrentPage()
            } else if currentIndex == pager.totalCount - 1 {
                scrollToLastPage()
            } else {
                scrollToNextPage()
            }
        } else {
            doRemoveCurrentPage()
        }
    }

    /// 预加载 Cell（性能优化）
    public func preloadCell(withIdentifier identifier: String) {
        guard !preloadedIdentifiers.contains(identifier) else { return }
        preloadedIdentifiers.insert(identifier)

        // 预创建 2 个实例
        for _ in 0..<2 {
            let cell = dequeueReusableCell(withIdentifier: identifier)
            saveToReusablePool(cell)
        }
    }

    // MARK: - 公开方法：查询

    /// 获取 Cell 对应的索引（映射逻辑收敛到 SlotTray）
    public func indexForCell(_ cell: ZHHMediaScrollViewCell) -> Int? {
        guard let slot = slotTray.slot(of: cell) else { return nil }
        return slotTray.row(in: slot, currentIndex: currentIndex, totalCount: pager.totalCount, focusSlot: focusSlot)
    }

    /// 获取索引对应的 Cell（映射逻辑收敛到 SlotTray；焦点槽由 currentIndex 推导，不依赖 currentCell）
    public func cellForRow(at index: Int) -> ZHHMediaScrollViewCell? {
        let focus = SlotTray.focusSlot(forRowAt: currentIndex, totalCount: pager.totalCount)
        guard let slot = slotTray.slot(forRowAt: index, currentIndex: currentIndex, totalCount: pager.totalCount, focusSlot: focus) else { return nil }
        return slotTray[slot]
    }
}
