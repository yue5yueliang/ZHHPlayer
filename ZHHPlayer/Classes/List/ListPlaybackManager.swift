//
//  ListPlaybackManager.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  列表自动播放管理器；不劫持 UIScrollViewDelegate，由宿主在滚动回调中显式转发。
//

import UIKit

/// 为 indexPath 提供媒体和承载 `videoView` 的容器。
public protocol ListPlaybackDataSource: AnyObject {
    /// 返回指定位置的媒体；无可播内容时返回 nil。
    func listPlaybackManager(_ manager: ListPlaybackManager, mediaAt indexPath: IndexPath) -> PlayerMedia?
    /// 返回指定位置的播放容器视图。
    func listPlaybackManager(_ manager: ListPlaybackManager, containerAt indexPath: IndexPath) -> UIView?
}

/// 为列表预加载提供业务 id 与「当前之后」的窗口条目。
public protocol ListPlaybackPreloadDataSource: AnyObject {
    /// 指定行的预加载主键（如 vid）；无则该行不走 promote。
    func listPlaybackManager(_ manager: ListPlaybackManager, preloadIdAt indexPath: IndexPath) -> String?
    /// 返回 `indexPath` **之后**最多 `limit` 条预加载候选（不含当前行）。
    func listPlaybackManager(
        _ manager: ListPlaybackManager,
        preloadItemsAfter indexPath: IndexPath,
        limit: Int
    ) -> [PlayerPreloadItem]
}

/// 决定多个可见 cell 中哪一个应当播放，可替换以实现短视频或广告等策略。
public protocol ListPlaybackCandidatePolicy {
    /// 在可见容器中选出应播放的 indexPath。
    func candidate(in scrollView: UIScrollView, containers: [(IndexPath, UIView)]) -> IndexPath?
}

/// 播放中 cell 滑出可视区后的行为。
public enum ListPlaybackOutOfSightBehavior {
    /// 停止播放并卸下 Host。
    case stop
    /// 转入应用内小窗继续播放（需配置 `smallFloatWindowManager` 与 `floatingContainer`）。
    case float
}

/// 默认策略：选择在滚动可视区域中占比最大的容器。
public struct MostVisibleCandidatePolicy: ListPlaybackCandidatePolicy {
    public init() {}

    /// 按可视面积占比选出最大者。
    public func candidate(in scrollView: UIScrollView, containers: [(IndexPath, UIView)]) -> IndexPath? {
        containers.max { lhs, rhs in
            ListPlaybackVisibility.ratio(of: lhs.1, in: scrollView) < ListPlaybackVisibility.ratio(of: rhs.1, in: scrollView)
        }?.0
    }
}

/// 列表自动播放管理器。
///
/// 职责：在滚动列表中切换播放 cell，可选滑出后进小窗；可挂 `PlayerPreloadPool` 做后续预载。
/// 用法：宿主在 `scrollViewDidScroll` / 滚动结束回调中显式转发；注入 `dataSource` 提供媒体与容器。
@MainActor
public final class ListPlaybackManager {
    // MARK: - 依赖与状态

    /// 当前正式播放会话；预加载 `promote` 后会换绑。
    public private(set) var session: PlayerSession
    /// `videoView` 归属管理；随 promote 换 Session。
    public private(set) var host: PlayerHost
    /// 监听的滚动视图。
    public weak var scrollView: UIScrollView?
    /// 媒体与容器数据源。
    public weak var dataSource: ListPlaybackDataSource?
    /// 预加载数据源（id + 后续窗口）；与 `preloadPool` 同时设置才生效。
    public weak var preloadDataSource: ListPlaybackPreloadDataSource?
    /// 跟焦预加载池；竖滑 / 列表后续页预载。
    public var preloadPool: PlayerPreloadPool?
    /// 候选 cell 选择策略。
    public var candidatePolicy: ListPlaybackCandidatePolicy
    /// 当前正在播放的 indexPath。
    public private(set) var playingIndexPath: IndexPath?
    /// 是否处于应用内小窗态。
    public private(set) var isFloating = false

    // MARK: - 行为配置

    /// 滚动时是否立即切换；默认等待停止滚动，减少快速滑动期间的无效加载。
    public var playsWhileScrolling = false
    /// 滚动结束后是否自动播放最佳候选；点击播场景设为 `false`，仅 `play(at:)` 起播。
    public var autoPlayOnScrollEnd = true
    /// 滑出可视区后的行为，默认停止。
    public var outOfSightBehavior: ListPlaybackOutOfSightBehavior = .stop
    /// 消失比例阈值（0...1），达到后触发 `outOfSightBehavior`。
    public var disappearPercent: CGFloat = 0.5 {
        didSet { disappearPercent = min(max(0, disappearPercent), 1) }
    }
    /// 重新出现比例阈值（0...1）；浮窗模式下达到后回到 cell。
    public var appearPercent: CGFloat = 0 {
        didSet { appearPercent = min(max(0, appearPercent), 1) }
    }
    /// 应用内小窗管理器；`outOfSightBehavior == .float` 时必填。
    public weak var smallFloatWindowManager: SmallFloatWindowManager? {
        didSet { bindFloatWindowCallbacks() }
    }
    /// 小窗挂载容器，通常是页面根视图。
    public weak var floatingContainer: UIView?
    /// 可选覆盖层（如默认控制栏）；随播放容器迁移，不进入 Session。
    public weak var overlayView: UIView?

    // MARK: - 可见性回调

    /// 播放中 cell 出现比例变化。
    public var onAppearing: ((IndexPath, CGFloat) -> Void)?
    /// 播放中 cell 消失比例变化。
    public var onDisappearing: ((IndexPath, CGFloat) -> Void)?
    /// 正式 Session 被 promote 换绑后回调，便于控制栏重新 `bind(session:)`。
    public var onSessionReplaced: ((PlayerSession) -> Void)?

    /// 是否已对当前播放项触发过滑出处理，避免重复。
    private var hasTriggeredOutOfSight = false
    /// 正式播放 Session 事件订阅（用于把 buffering 态同步给预加载池）。
    private var cancelPlayingObserve: (() -> Void)?

    // MARK: - 初始化

    /// 绑定滚动视图、会话、Host 与数据源。
    public init(
        scrollView: UIScrollView,
        session: PlayerSession,
        host: PlayerHost,
        dataSource: ListPlaybackDataSource,
        candidatePolicy: ListPlaybackCandidatePolicy = MostVisibleCandidatePolicy()
    ) {
        self.scrollView = scrollView
        self.session = session
        self.host = host
        self.dataSource = dataSource
        self.candidatePolicy = candidatePolicy
        bindPlayingSessionEvents()
    }

    // MARK: - 滚动转发

    /// 在 `scrollViewDidScroll` 中转发：跟踪可见比例，并在开启时切换候选。
    public func scrollViewDidScroll() {
        updateVisibilityForPlayingItem()
        guard playsWhileScrolling else { return }
        playBestCandidateIfNeeded()
    }

    /// 在 `scrollViewDidEndDecelerating`、`scrollViewDidEndDragging` 或程序滚动完成时转发。
    public func scrollViewDidEndScrolling() {
        updateVisibilityForPlayingItem()
        guard autoPlayOnScrollEnd else { return }
        playBestCandidateIfNeeded()
    }

    // MARK: - 播控

    /// 在指定 indexPath 加载并播放；优先 `preloadPool.promote`，再刷新后续预载窗口。
    public func play(at indexPath: IndexPath) {
        guard let dataSource, let media = dataSource.listPlaybackManager(self, mediaAt: indexPath),
              let container = dataSource.listPlaybackManager(self, containerAt: indexPath) else { return }
        dismissFloatingIfNeeded(attachTo: container)
        attachOverlay(to: container)
        playingIndexPath = indexPath
        hasTriggeredOutOfSight = false

        // 优先提升预载 Session，避免同 URL 二次 load 丢掉首帧缓冲
        let preloadId = preloadDataSource?.listPlaybackManager(self, preloadIdAt: indexPath)
        if let preloadId, let promoted = preloadPool?.promote(id: preloadId) {
            adoptPromotedSession(promoted, container: container)
        } else {
            host.attach(to: container)
            session.load(media)
            session.play()
        }

        refreshPreloadWindow(after: indexPath)
    }

    /// 停止播放并卸下 Host / 覆盖层；同时取消预载窗口。
    public func stop() {
        dismissFloatingIfNeeded(attachTo: nil)
        detachOverlay()
        playingIndexPath = nil
        hasTriggeredOutOfSight = false
        session.stop()
        host.detach()
        preloadPool?.cancelAll()
    }

    /// 按当前播放行刷新「之后 N 条」预载窗口。
    public func refreshPreloadWindow(after indexPath: IndexPath) {
        guard let preloadPool, let preloadDataSource else { return }
        // 按各档位最大窗口要数；池内再按当前网络截断
        let maxCount = max(
            preloadPool.configuration.wifi.maxPreloadCount,
            preloadPool.configuration.goodCellular.maxPreloadCount,
            preloadPool.configuration.poorCellular.maxPreloadCount
        )
        let items = preloadDataSource.listPlaybackManager(self, preloadItemsAfter: indexPath, limit: maxCount)
        preloadPool.updateWindow(items: items)
    }

    /// 采纳 promote 出来的 Session：停旧会话、换绑 Host、起播并通知控制栏。
    private func adoptPromotedSession(_ promoted: PlayerSession, container: UIView) {
        if session !== promoted {
            session.stop()
        }
        host.replaceSession(promoted)
        host.attach(to: container)
        session = promoted
        bindPlayingSessionEvents()
        onSessionReplaced?(promoted)
        promoted.play()
    }

    /// 订阅正式播放 Session：buffering 时让预载池降并发。
    private func bindPlayingSessionEvents() {
        cancelPlayingObserve?()
        cancelPlayingObserve = session.observe { [weak self] event in
            guard let self else { return }
            guard case .stateChanged(let state) = event else { return }
            switch state {
            case .buffering:
                self.preloadPool?.isPlayingBuffering = true
            case .playing, .paused, .ready, .ended, .failed, .idle, .loading:
                self.preloadPool?.isPlayingBuffering = false
            }
        }
    }

    // MARK: - 私有：候选与可见性

    /// 按策略切换到最佳候选；浮窗态不切换。
    private func playBestCandidateIfNeeded() {
        guard !isFloating else { return }
        guard let scrollView, let dataSource else { return }
        let containers = visibleContainers(in: scrollView, dataSource: dataSource)
        guard let candidate = candidatePolicy.candidate(in: scrollView, containers: containers),
              candidate != playingIndexPath else { return }
        play(at: candidate)
    }

    /// 跟踪当前播放项的可见比例，并处理滑出 / 回落。
    private func updateVisibilityForPlayingItem() {
        guard let playingIndexPath, let scrollView else { return }

        // 浮窗模式下优先尝试回到 cell。
        if isFloating {
            guard let container = dataSource?.listPlaybackManager(self, containerAt: playingIndexPath) else { return }
            let appear = ListPlaybackVisibility.ratio(of: container, in: scrollView)
            onAppearing?(playingIndexPath, appear)
            if appear >= appearPercent {
                dismissFloatingIfNeeded(attachTo: container)
                hasTriggeredOutOfSight = false
            }
            return
        }

        guard let container = dataSource?.listPlaybackManager(self, containerAt: playingIndexPath) else {
            // cell 已复用不可见，按完全消失处理。
            handleOutOfSight(for: playingIndexPath, disappearRatio: 1)
            return
        }

        // 计算当前播放 cell 在 scrollView 坐标系下的占比
        let visible = ListPlaybackVisibility.ratio(of: container, in: scrollView)
        let disappear = 1 - visible
        onAppearing?(playingIndexPath, visible)
        onDisappearing?(playingIndexPath, disappear)
        if disappear >= disappearPercent {
            handleOutOfSight(for: playingIndexPath, disappearRatio: disappear)
        } else {
            hasTriggeredOutOfSight = false
        }
    }

    /// 按 `outOfSightBehavior` 停止或进小窗。
    private func handleOutOfSight(for indexPath: IndexPath, disappearRatio: CGFloat) {
        guard !hasTriggeredOutOfSight else { return }
        hasTriggeredOutOfSight = true
        onDisappearing?(indexPath, disappearRatio)

        // 按配置停止播放或进小窗
        switch outOfSightBehavior {
        case .stop:
            stop()
        case .float:
            guard let smallFloatWindowManager, let floatingContainer else {
                stop()
                return
            }
            bindFloatWindowCallbacks()
            smallFloatWindowManager.show(in: floatingContainer)
            if let floatContainer = smallFloatWindowManager.host.containerView {
                attachOverlay(to: floatContainer)
            }
            isFloating = true
        }
    }

    /// 绑定小窗关闭回调，保证用户点关闭时清掉浮窗态并停播。
    private func bindFloatWindowCallbacks() {
        smallFloatWindowManager?.onCloseTap = { [weak self] in
            self?.handleUserClosedFloat()
        }
    }

    /// 用户关闭小窗：清 `isFloating`、停 Session、卸下 Host。
    private func handleUserClosedFloat() {
        guard isFloating else {
            smallFloatWindowManager?.hideAndDetach()
            return
        }
        isFloating = false
        playingIndexPath = nil
        hasTriggeredOutOfSight = false
        detachOverlay()
        session.stop()
        smallFloatWindowManager?.hideAndDetach()
    }

    /// 关闭小窗并可选迁回指定容器。
    private func dismissFloatingIfNeeded(attachTo container: UIView?) {
        guard isFloating else {
            if let container {
                host.attach(to: container)
                attachOverlay(to: container)
            }
            return
        }
        // 先清浮窗态，避免 hide 回调与用户关闭路径互相干扰。
        isFloating = false
        if let container {
            smallFloatWindowManager?.hide(attachTo: container)
            attachOverlay(to: container)
        } else {
            smallFloatWindowManager?.hideAndDetach()
            detachOverlay()
        }
    }

    /// 将覆盖层铺满播放容器。
    private func attachOverlay(to container: UIView) {
        guard let overlayView else { return }
        overlayView.removeFromSuperview()
        overlayView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(overlayView)
        NSLayoutConstraint.activate([
            overlayView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            overlayView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            overlayView.topAnchor.constraint(equalTo: container.topAnchor),
            overlayView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }

    /// 卸下覆盖层。
    private func detachOverlay() {
        overlayView?.removeFromSuperview()
    }

    /// 收集当前可见 cell 的容器。
    private func visibleContainers(in scrollView: UIScrollView, dataSource: ListPlaybackDataSource) -> [(IndexPath, UIView)] {
        let indexPaths: [IndexPath]
        if let tableView = scrollView as? UITableView { indexPaths = tableView.indexPathsForVisibleRows ?? [] }
        else if let collectionView = scrollView as? UICollectionView { indexPaths = collectionView.indexPathsForVisibleItems }
        else { return [] }
        return indexPaths.compactMap { indexPath in
            dataSource.listPlaybackManager(self, containerAt: indexPath).map { (indexPath, $0) }
        }
    }
}

/// 列表可见面积比计算（统一在 `scrollView` 坐标系内求交）。
public enum ListPlaybackVisibility {
    /// 返回 frame 与 viewport 的面积交叠比（0...1）；二者须同一坐标系。
    public static func ratio(frame: CGRect, viewport: CGRect) -> CGFloat {
        guard frame.width > 0, frame.height > 0 else { return 0 }
        let visible = frame.intersection(viewport)
        guard !visible.isNull, !visible.isEmpty else { return 0 }
        return max(0, visible.width * visible.height / (frame.width * frame.height))
    }

    /// 将 view 转到 scrollView 坐标系后与 `scrollView.bounds` 求交叠比。
    public static func ratio(of view: UIView, in scrollView: UIScrollView) -> CGFloat {
        let frame = view.convert(view.bounds, to: scrollView)
        return ratio(frame: frame, viewport: scrollView.bounds)
    }
}
