//
//  BaseTablePlayerViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer
import SnapKit

/// UITableView 列表播放器基类，对齐 ZF 各 TableView 控制器共有的脚手架。
///
/// 职责：加载 data.json 布局、创建列表播放器与控制层、转发滚动事件、提供「播放某行 + 设置标题封面」
/// 与「推入共享播放器详情页」两个通用动作；各 Demo 子类只覆盖自己差异化的配置与回调。
/// 用法：子类重写 `loadData()`（数据来源）、`configurePlayer()`（阈值 / 回调）、`configureCell(_:at:)`（cell 样式）。
class BaseTablePlayerViewController: DemoDetailViewController {

    // MARK: - 属性

    /// 行布局（高度与 frame 的来源）
    var layouts: [DemoTableCellLayout] = []

    /// 与布局一一对应的播放地址
    var urls: [URL] = []

    /// 列表
    private(set) lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.separatorStyle = .none
        tableView.estimatedRowHeight = 0
        tableView.estimatedSectionHeaderHeight = 0
        tableView.estimatedSectionFooterHeight = 0
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.backgroundColor = .white
        tableView.register(PlayerListCell.self, forCellReuseIdentifier: PlayerListCell.reuseIdentifier)
        tableView.register(DemoOtherCell.self, forCellReuseIdentifier: DemoOtherCell.reuseIdentifier)
        return tableView
    }()

    /// 控制层
    let controlView = ZHHPlayerControlView()

    /// 播放内核
    let playerManager = ZHHAVPlayerManager()

    /// cell 是否使用白底黑字普通样式（明暗列表需要保留黑底遮罩，返回 false）
    var usesNormalCellStyle: Bool { true }

    /// 点击行是否推入共享播放器详情页（Header 等无详情的页面可关闭）
    var pushesDetailOnSelect: Bool { true }

    // MARK: - 初始化

    init() {
        super.init(nibName: nil, bundle: nil)
        stopsPlayingCellOnDeinit = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        setupUI()
        setupConstraints()

        // 先有数据再建播放器，播放器需要 assetURLs 与 containerViewTag
        loadData()
        player = makePlayer()
        player.controlView = makePlayerControl()
        controlView.prepareShowLoading = true
        player.orientationWillChange = { [weak self] _, _ in self?.setNeedsStatusBarAppearanceUpdate() }
        player.playerDidToEnd = { [weak self] _ in self?.playerDidToEnd() }
        configurePlayer()
    }

    // MARK: - 子类可重写

    /// 加载列表数据：默认使用标准布局
    func loadData() {
        layouts = DemoMediaCatalog.makeLayouts()
        urls = DemoMediaCatalog.items.map(\.url)
    }

    /// 创建播放器：默认以 cell 内 tag=100 的封面为容器
    func makePlayer() -> ZHHPlayerController {
        let player = ZHHPlayerController(scrollView: tableView, playerManager: playerManager, containerViewTag: PlayerListCell.playerContainerTag)
        player.assetURLs = urls
        return player
    }

    /// 实际挂到播放器的控制层，默认就是 `controlView`；微信样式等重写返回自定义控制层
    func makePlayerControl() -> UIView & ZHHPlayerMediaControl { controlView }

    /// 开始播放某行后展示标题 / 封面 / 全屏模式
    func showVideoInfo(_ data: PlayerMediaItem) {
        controlView.showTitle(data.title, coverURLString: data.thumbnailURL, fullScreenMode: data.fullScreenMode)
    }

    /// 子类在此设置播放阈值、手势与回调（基类已完成最小公共配置）
    func configurePlayer() {}

    /// 播放结束：默认停止当前 cell 的播放
    func playerDidToEnd() {
        player.stopCurrentPlayingCell()
    }

    /// 额外配置 cell（明暗遮罩、播放按钮行为等）
    func configureCell(_ cell: PlayerListCell, at indexPath: IndexPath) {}

    /// 点击某行播放按钮 / 封面
    func handlePlayTapped(at indexPath: IndexPath) {
        playTheVideoAtIndexPath(indexPath, scrollPosition: .none)
    }

    /// 行数
    func numberOfRows() -> Int { layouts.count }

    /// 构造某行 cell，子类（混合列表）可重写
    func makeCell(for tableView: UITableView, at indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: PlayerListCell.reuseIdentifier, for: indexPath) as! PlayerListCell
        cell.layout = layouts[layoutIndex(for: indexPath) ?? indexPath.row]
        if usesNormalCellStyle { cell.setNormalMode() }
        cell.onPlayTapped = { [weak self] in self?.handlePlayTapped(at: indexPath) }
        configureCell(cell, at: indexPath)
        return cell
    }

    /// 某行高度，子类（混合列表）可重写
    func height(forRowAt indexPath: IndexPath) -> CGFloat {
        layouts[layoutIndex(for: indexPath) ?? indexPath.row].height
    }

    /// 行到布局下标的映射：默认一行一条数据，混合列表重写为每 3 行取 1 条，非视频行返回 nil
    func layoutIndex(for indexPath: IndexPath) -> Int? {
        layouts.indices.contains(indexPath.row) ? indexPath.row : nil
    }

    /// 点击某行，默认推入共享播放器详情页
    func didSelect(rowAt indexPath: IndexPath) {
        if pushesDetailOnSelect { pushDetail(at: indexPath) }
    }
}

// MARK: - 通用动作

extension BaseTablePlayerViewController {

    /// 播放指定行并设置标题 / 封面 / 全屏模式（对应 ZF playTheVideoAtIndexPath:scrollPosition:）
    ///
    /// - Parameters:
    ///   - indexPath: 行
    ///   - scrollPosition: 为 `.none` 时原地播放，否则先动画滚动再播放
    func playTheVideoAtIndexPath(_ indexPath: IndexPath, scrollPosition: ZHHPlayerScrollViewScrollPosition) {
        guard let index = layoutIndex(for: indexPath) else { return }

        let data = layouts[index].data
        if scrollPosition == .none {
            player.playTheIndexPath(indexPath, assetURL: data.url)
        } else {
            player.playTheIndexPath(indexPath, assetURL: data.url, scrollPosition: scrollPosition, animated: true)
        }

        showVideoInfo(data)
    }

    /// 推入详情页并复用同一个播放器（对应 ZF didSelectRow 逻辑）
    func pushDetail(at indexPath: IndexPath) {
        // 点击的不是正在播放的行：先停掉旧的
        if player.playingIndexPath != indexPath { player.stopCurrentPlayingCell() }

        // 当前没有在播放：先开始播放，再带着播放器进入详情
        if !player.currentPlayerManager.isPlaying { playTheVideoAtIndexPath(indexPath, scrollPosition: .none) }

        let detail = DemoPlayerDetailViewController(player: player)
        detail.detailPopCallback = { [weak self] in
            guard let self else { return }

            // 详情页里已播完 / 停止：直接停掉，否则把播放视图挂回 cell
            if self.player.currentPlayerManager.playState == .playStopped {
                self.player.stopCurrentPlayingCell()
            } else {
                self.player.addPlayerViewToCell()
            }
        }
        detail.detailPlayCallback = { [weak self] in self?.playTheVideoAtIndexPath(indexPath, scrollPosition: .none) }
        navigationController?.pushViewController(detail, animated: true)
    }

    /// 安装自动播放回调：滚动停止且当前无播放时播放目标行
    func setupAutoPlayCallbacks() {
        player.zhh_scrollViewDidEndScrollingCallback = { [weak self] indexPath in
            guard let self, self.player.playingIndexPath == nil else { return }
            self.playTheVideoAtIndexPath(indexPath, scrollPosition: .none)
        }
    }

    /// 首次出现 / 返回时筛选应播放的 cell 并播放（已在播放时不重复触发）
    func playShouldPlayCell() {
        player.zhh_filterShouldPlayCellWhileScrolled { [weak self] indexPath in
            guard let self, self.player.playingIndexPath == nil else { return }
            self.playTheVideoAtIndexPath(indexPath, scrollPosition: .none)
        }
    }
}

// MARK: - 布局

private extension BaseTablePlayerViewController {

    /// 添加子视图
    func setupUI() {
        view.addSubview(tableView)
    }

    /// 约束：顶部贴安全区（导航栏下沿），其余贴边
    func setupConstraints() {
        tableView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            make.leading.trailing.bottom.equalToSuperview()
        }
    }
}

// MARK: - UITableViewDataSource / UITableViewDelegate

extension BaseTablePlayerViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        numberOfRows()
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        makeCell(for: tableView, at: indexPath)
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        height(forRowAt: indexPath)
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        didSelect(rowAt: indexPath)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        DemoScrollForwarding.forwardScrollEvents(scrollView)
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        DemoScrollForwarding.forwardEndDecelerating(scrollView)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        DemoScrollForwarding.forwardEndDragging(scrollView, willDecelerate: decelerate)
    }

    func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {
        DemoScrollForwarding.forwardScrollToTop(scrollView)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        DemoScrollForwarding.forwardBeginDragging(scrollView)
    }
}
