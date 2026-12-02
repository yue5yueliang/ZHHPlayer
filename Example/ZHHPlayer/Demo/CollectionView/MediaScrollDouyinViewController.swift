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
/// - 停稳后在 `didEndScrollingTo` 里把 Host 挂到当前 Cell 封面并切源
/// - 离开页在 `didEndDisplaying` 里暂停，避免后台继续播相邻页
/// - 竖屏用 `DouyinControlView`，横屏全屏换 `PlayerControlView`，两者绑定同一个会话，无需手动同步进度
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

    private let session = PlayerSession(engine: AVPlayerManager())
    private lazy var host = PlayerHost(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)

    /// 进入横屏后用的全屏控制层（竖屏时不上屏）
    private lazy var fullControlView = PlayerControlView(session: session)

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

    /// 普通容器播放器：Host 在停稳后才挂到 Cell 封面，避免首帧铺满整页闪一下
    func setupPlayer() {
        controlView.bind(session: session)

        // 横屏全屏：把 PlayerControlView 作为旋转 overlay，进出全屏时与竖屏控制层互换
        landscapeRotation.overlayView = fullControlView
        fullControlView.onFullscreenTap = { [weak self] in self?.landscapeRotation.enter() }
        fullControlView.onExitFullscreenTap = { [weak self] in self?.landscapeRotation.exit() }
        fullControlView.onLockTap = { [weak self] locked in self?.landscapeRotation.updateLockedScreen(locked) }
        landscapeRotation.onLockChanged = { [weak self] locked in self?.fullControlView.updateLockedScreen(locked) }
        landscapeRotation.onFullscreenChanged = { [weak self] isFullscreen in
            self?.updateFullscreenDisplay(isFullscreen)
        }

        // 播完循环播放
        cancelObservation = session.observe { [weak self] event in
            guard let self, case let .stateChanged(state) = event, case .ended = state else { return }
            self.session.replay()
        }
    }

    /// 加载数据并按 pending 下标定位；MediaScroll 首次 `reloadData` 用 `defaultIndex`
    func reloadAndPlayPendingIfNeeded() {
        let index = pendingPlayIndex ?? mediaScrollView.currentIndex
        pendingPlayIndex = nil
        let safeIndex = max(0, min(index, max(items.count - 1, 0)))
        mediaScrollView.defaultIndex = safeIndex
        mediaScrollView.reloadData()
    }

    /// 把 Host 与控制层挂到指定 MediaScroll Cell 并切源
    func playMedia(at index: Int, cell: ZHHMediaScrollViewCell) {
        guard items.indices.contains(index), let douyinCell = cell as? DemoMediaScrollDouyinCell else { return }
        let data = items[index]
        let container = douyinCell.playerContainer

        // 视频区与竖屏控制层迁到当前页封面
        host.attach(to: container)
        attachControlView(to: container)
        playingContainer = container
        playingMediaIndex = index

        // 切源：先复位竖屏控制层，再加载播放；横屏壳同步标题与封面
        controlView.resetControlView()
        fullControlView.setTitle(data.title)
        DemoImageLoading.setImage(fullControlView.coverImageView, urlString: data.thumbnailURL)
        session.load(PlayerMedia(url: data.url, title: data.title))
        session.play()

        // 滑到末页预加载更多
        if index == items.count - 1 {
            loadMore()
        }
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
