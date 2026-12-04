//
//  MediaScrollDouyinViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer
import SnapKit

/// 竖滑短视频参考实现：播放内核（PlayerSession / PlayerHost）+ Demo 自研 UI（不依赖库默认长视频壳）。
///
/// 边界：
/// - 库侧：`PlayerSession` / `PlayerHost` / `LandscapeRotationManager` / `PlayerControlView`（仅横屏全屏时使用）
/// - Demo 侧：`DouyinControlView`（细进度 + 加载）、底部 TabBar 占位 + SeekHud、`DemoDouyinContentView`、`ZHHMediaScrollView`
/// - 视频区不上铺满：底部预留 `DemoCommon.tabBarHeight`；SeekHud 高度与之对齐
///
/// 与 Table/Collection 分页路径的差异：
/// - 列表翻页与复用由 MediaScroll 的三槽模型负责，不走 `ListPlaybackManager`
/// - 停稳后优先 `PlayerPreloadPool.promote`，未命中再 `load`；并刷新「当前之后」预载窗口
/// - 离开页在 `didEndDisplaying` 里暂停，避免后台继续播相邻页
/// - 竖屏用 `DouyinControlView`，横屏全屏换 `PlayerControlView`，promote 后会重绑会话
final class MediaScrollDouyinViewController: UIViewController {

    // MARK: - 属性

    /// 媒资列表
    private var items: [PlayerMediaItem] = DemoMediaCatalog.items

    /// 竖滑容器（高度不含底部 TabBar 占位）
    private let mediaScrollView = ZHHMediaScrollView()

    /// 底部 TabBar 占位（黑底；长按快进时由 SeekHud 铺满）
    private let bottomBarView: UIView = {
        let view = UIView()
        view.backgroundColor = .black
        view.clipsToBounds = true
        return view
    }()

    /// Demo 短视频控制层（细进度 / 加载 / 长按快进，非库默认壳）
    private let controlView = DouyinControlView()

    /// 返回
    private let navigationBackButton: UIButton = {
        let button = UIButton(type: .custom)
        // 黑底页不依赖系统深浅色：模板渲染 + 白色 tint，浅色模式也可见
        button.setImage(UIImage(named: "icon_back_dark")?.withRenderingMode(.alwaysTemplate), for: .normal)
        button.tintColor = .white
        return button
    }()

    /// 进入后要定位播放的下标
    private var pendingPlayIndex: Int? = 0

    /// 当前正在播的 MediaScroll 下标（非 Table IndexPath）
    private var playingMediaIndex: Int?

    /// 当前播放页的封面容器（Host 与 DouyinControlView 的落点）
    private weak var playingContainer: UIView?

    /// 底部栏高度约束（safeArea 就绪后更新为 TabBar 总高）
    private var bottomBarHeightConstraint: Constraint?

    // MARK: - 播放

    /// 当前正式播放会话；预加载 promote 后会替换
    private var session = PlayerSession(engine: AVPlayerManager(), configuration: .feedPlaying())
    private lazy var host = PlayerHost(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)
    /// 跟焦预加载：当前之后最多 5 条 × 约 5 秒
    private let preloadPool = PlayerPreloadPool()

    /// 进入横屏后用的全屏控制层（竖屏时不上屏；promote 后重建）
    private var fullControlView: PlayerControlView!

    /// 取消会话订阅
    private var cancelObservation: (() -> Void)?

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupUI()
        setupConstraints()
        setupMediaScrollView()
        setupPlayer()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 首次布局完成后再 reload，保证 MediaScroll 拿到正确 page 高度
        if !mediaScrollView.bounds.isEmpty {
            reloadAndPlayPendingIfNeeded()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        if isMovingFromParent || isBeingDismissed {
            if landscapeRotation.isFullscreen {
                landscapeRotation.exit(animated: false)
            }
            session.stop()
            preloadPool.cancelAll()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateBottomBarHeightIfNeeded()
        // 首次有尺寸时加载；避免 bounds 为 0 时 contentSize 算错
        if mediaScrollView.numberOfRows == 0, !mediaScrollView.bounds.isEmpty {
            reloadAndPlayPendingIfNeeded()
        }
    }

    deinit {
        // 预加载池随 VC 释放即可；cancelAll 为 MainActor，勿在 deinit 调用
        cancelObservation?()
    }

    /// 页面本身只允许竖屏，横屏全屏由库内独立 Window 承担
    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    /// 对外：定位到指定下标播放（网格入口用）
    func playTheIndex(_ index: Int) {
        pendingPlayIndex = index
        if viewIfLoaded?.window != nil, !mediaScrollView.bounds.isEmpty {
            reloadAndPlayPendingIfNeeded()
        }
    }
}

// MARK: - 搭建

private extension MediaScrollDouyinViewController {

    /// 添加子视图
    func setupUI() {
        view.addSubview(mediaScrollView)
        view.addSubview(bottomBarView)
        view.addSubview(navigationBackButton)
        navigationBackButton.addTarget(self, action: #selector(navigationBackButtonClick), for: .touchUpInside)
        // SeekHud 铺满底部 TabBar 占位，高度与栏一致
        controlView.installSeekHud(in: bottomBarView)
    }

    /// SnapKit 约束：视频区在上，底部预留 TabBar 高
    func setupConstraints() {
        bottomBarView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            bottomBarHeightConstraint = make.height.equalTo(DemoCommon.tabBarHeight(safeAreaBottom: 0)).constraint
        }
        mediaScrollView.snp.makeConstraints { make in
            make.leading.trailing.top.equalToSuperview()
            make.bottom.equalTo(bottomBarView.snp.top)
        }
        navigationBackButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(15)
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.size.equalTo(44)
        }
    }

    /// safeArea 就绪后把底部栏高度改成真实 TabBar 总高
    func updateBottomBarHeightIfNeeded() {
        let height = DemoCommon.tabBarHeight(safeAreaBottom: view.safeAreaInsets.bottom)
        bottomBarHeightConstraint?.update(offset: height)
    }

    /// 注册 Cell、绑定代理
    func setupMediaScrollView() {
        mediaScrollView.register(DemoMediaScrollDouyinCell.self, forCellReuseIdentifier: DemoMediaScrollDouyinCell.reuseIdentifier)
        mediaScrollView.dataSource = self
        mediaScrollView.mediaDelegate = self
        mediaScrollView.backgroundColor = .black
    }

    /// 普通容器播放器：Host 在停稳后才挂到 Cell；预加载池跟焦后续条目
    func setupPlayer() {
        rebuildFullscreenControl(for: session)
        bindPlayingSession(session)

        landscapeRotation.onFullscreenChanged = { [weak self] isFullscreen in
            self?.updateFullscreenDisplay(isFullscreen)
        }
    }

    /// 绑定竖屏控制层与 ended 循环；promote 换会话后重调
    func bindPlayingSession(_ playing: PlayerSession) {
        controlView.bind(session: playing)
        cancelObservation?()
        cancelObservation = playing.observe { [weak self] event in
            guard let self else { return }
            switch event {
            case .stateChanged(let state):
                // 播完循环；缓冲态告诉预载池降并发
                if case .ended = state {
                    self.session.replay()
                }
                self.preloadPool.isPlayingBuffering = {
                    if case .buffering = state { return true }
                    return false
                }()
            default:
                break
            }
        }
    }

    /// 重建横屏控制层并挂到旋转管理器（Session promote 后必须换新）
    func rebuildFullscreenControl(for playing: PlayerSession) {
        let control = PlayerControlView(session: playing)
        control.onFullscreenTap = { [weak self] in self?.landscapeRotation.enter() }
        control.onExitFullscreenTap = { [weak self] in self?.landscapeRotation.exit() }
        control.onLockTap = { [weak self] locked in self?.landscapeRotation.updateLockedScreen(locked) }
        landscapeRotation.onLockChanged = { [weak self] locked in self?.fullControlView?.updateLockedScreen(locked) }
        fullControlView = control
        landscapeRotation.overlayView = control
    }

    /// 加载数据并按 pending 下标定位；MediaScroll 首次 `reloadData` 用 `defaultIndex`
    func reloadAndPlayPendingIfNeeded() {
        let index = pendingPlayIndex ?? mediaScrollView.currentIndex
        pendingPlayIndex = nil
        let safeIndex = max(0, min(index, max(items.count - 1, 0)))
        mediaScrollView.defaultIndex = safeIndex
        mediaScrollView.reloadData()
    }

    /// 把 Host 与控制层挂到指定 MediaScroll Cell；优先 promote 预载 Session
    func playMedia(at index: Int, cell: ZHHMediaScrollViewCell) {
        guard items.indices.contains(index), let douyinCell = cell as? DemoMediaScrollDouyinCell else { return }
        let data = items[index]
        let container = douyinCell.playerContainer
        let mediaId = preloadId(for: data, index: index)
        let media = PlayerMedia(url: data.url, title: data.title)

        playingContainer = container
        playingMediaIndex = index
        controlView.resetControlView()
        fullControlView.setTitle(data.title)
        DemoImageLoading.setImage(fullControlView.coverImageView, urlString: data.thumbnailURL)

        // 优先提升预载 Session，保留已缓冲首帧
        if let promoted = preloadPool.promote(id: mediaId) {
            if session !== promoted {
                session.stop()
            }
            session = promoted
            host.replaceSession(promoted)
            host.attach(to: container)
            attachControlView(to: container)
            rebuildFullscreenControl(for: promoted)
            bindPlayingSession(promoted)
            promoted.play()
        } else {
            host.attach(to: container)
            attachControlView(to: container)
            session.load(media)
            session.play()
        }

        // 刷新「当前之后」预载窗口（不含当前）
        refreshPreloadWindow(after: index)

        // 滑到末页预加载更多列表数据
        if index == items.count - 1 {
            loadMore()
        }
    }

    /// Demo 无业务 vid 时用「下标 + URL」作稳定键
    func preloadId(for item: PlayerMediaItem, index: Int) -> String {
        "\(index)|\(item.videoURL)"
    }

    /// 预载当前 index 之后最多 N 条（池内再按网络档位截断）
    func refreshPreloadWindow(after index: Int) {
        let maxCount = max(
            preloadPool.configuration.wifi.maxPreloadCount,
            preloadPool.configuration.goodCellular.maxPreloadCount
        )
        guard maxCount > 0 else {
            preloadPool.updateWindow(items: [])
            return
        }

        var upcoming: [PlayerPreloadItem] = []
        let start = index + 1
        let end = min(items.count, start + maxCount)
        guard start < end else {
            preloadPool.updateWindow(items: [])
            return
        }

        for next in start..<end {
            let item = items[next]
            upcoming.append(
                PlayerPreloadItem(
                    id: preloadId(for: item, index: next),
                    media: PlayerMedia(url: item.url, title: item.title)
                )
            )
        }
        preloadPool.updateWindow(items: upcoming)
    }

    /// 竖屏控制层铺满播放容器（单实例，在各页之间迁移）
    func attachControlView(to container: UIView) {
        controlView.removeFromSuperview()
        container.addSubview(controlView)
        controlView.snp.remakeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    /// 横屏全屏开关：互换竖屏 / 全屏控制层，退出后把 Host 与竖屏控制层放回当前页封面
    func updateFullscreenDisplay(_ isFullscreen: Bool) {
        fullControlView.updateFullscreenMode(isFullscreen)
        guard !isFullscreen else {
            controlView.isHidden = true
            return
        }

        // 退出：旋转管理器的承载视图会留在封面里，Host 迁回封面后要把它摘掉，避免盖住后续页的封面
        let rotationContentView = host.containerView
        if let container = playingContainer {
            host.attach(to: container)
            attachControlView(to: container)
        }
        fullControlView.removeFromSuperview()
        if rotationContentView !== playingContainer { rotationContentView?.removeFromSuperview() }
        controlView.isHidden = false
    }

    /// 追加一页数据（循环 catalog）
    func loadMore() {
        let previousCount = items.count
        items.append(contentsOf: DemoMediaCatalog.items)
        // MediaScroll 无批量插入 API：保持当前页，用 reloadData(at:) 重建三槽
        mediaScrollView.reloadData(at: min(mediaScrollView.currentIndex, previousCount - 1))
    }

    /// 导航返回
    @objc func navigationBackButtonClick() {
        navigationController?.popViewController(animated: true)
    }
}

// MARK: - DemoDouyinCellDelegate

extension MediaScrollDouyinViewController: DemoDouyinCellDelegate {

    /// 横屏视频「全屏观看」：进入 / 退出横屏全屏
    func douyinRotation() {
        if landscapeRotation.isFullscreen {
            landscapeRotation.exit()
        } else {
            landscapeRotation.enter()
        }
    }
}

// MARK: - ZHHMediaScrollViewDataSource

extension MediaScrollDouyinViewController: ZHHMediaScrollViewDataSource {

    func numberOfRows(in scrollView: ZHHMediaScrollView) -> Int {
        items.count
    }

    func scrollView(_ scrollView: ZHHMediaScrollView, cellForRowAt index: Int) -> ZHHMediaScrollViewCell {
        let cell: DemoMediaScrollDouyinCell = scrollView.dequeueReusableCell(withIdentifier: DemoMediaScrollDouyinCell.reuseIdentifier, for: index)
        cell.rotationDelegate = self
        cell.data = items[index]
        return cell
    }
}

// MARK: - ZHHMediaScrollViewDelegate

extension MediaScrollDouyinViewController: ZHHMediaScrollViewDelegate {

    func scrollView(_ scrollView: ZHHMediaScrollView, didEndDisplaying cell: ZHHMediaScrollViewCell, forRowAt index: Int) {
        // 离开正在播的那一页：暂停，避免后台出声
        guard index == playingMediaIndex else { return }
        session.pause()
        playingMediaIndex = nil
    }

    func scrollView(_ scrollView: ZHHMediaScrollView, didEndScrollingTo cell: ZHHMediaScrollViewCell, forRowAt index: Int) {
        playMedia(at: index, cell: cell)
    }
}
