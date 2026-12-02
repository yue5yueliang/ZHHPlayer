//
//  TableWeChatViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import SnapKit
import ZHHPlayer

/// 微信朋友圈样式（当前），对齐 ZFWChatViewController。
///
/// 差异点：视频区固定 200x200 方形布局、封面与视频均为 aspectFill；禁用滑动手势；
/// 点击播放后直接进入竖屏全屏（状态栏隐藏、按视频比例 aspectFit）；列表内联使用只显示加载圈的
/// `DemoWeChatControlView`；播完循环播放。
///
/// 当前没有竖屏旋转 API：竖屏全屏用 present 黑底宿主页承载 Host，并换成 `PlayerControlView` 作为全屏控制栏。
final class TableWeChatViewController: BaseListPlayerViewController {

    // MARK: - 属性

    /// 微信样式内联控制层
    private let weChatControlView = DemoWeChatControlView()

    /// 是否处于竖屏全屏
    private var isPortraitFullscreen = false

    /// 进入竖屏全屏时的行（退出后 Host 迁回该行封面）
    private var fullscreenIndexPath: IndexPath?

    // MARK: - 初始化

    /// 视频填满方形区域 + 进度记忆（对齐旧页 `scalingMode` / `resumePlayRecord`）。
    init() {
        super.init(configuration: PlayerConfiguration(scalingMode: .aspectFill, resumePlayRecord: true))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "微信朋友圈"
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        playShouldPlayCell()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .default }

    // MARK: - 数据 / 播放配置

    override func loadData() {
        layouts = DemoMediaCatalog.makeWeChatLayouts()
    }

    override func configureListPlayback() {
        // 滚动停止与滚动中都自动找到合适的 cell；消失比例 0.4 时停止
        listPlayback.autoPlayOnScrollEnd = true
        listPlayback.playsWhileScrolling = true
        listPlayback.disappearPercent = 0.4
        listPlayback.appearPercent = 0.6
        listPlayback.outOfSightBehavior = .stop

        // 列表内联只放加载圈；单击进入竖屏全屏
        weChatControlView.bind(session: session)
        weChatControlView.onSingleTap = { [weak self] in self?.enterPortraitFullscreen() }
        listPlayback.overlayView = weChatControlView

        // 全屏控制栏：不走横屏旋转，退出键对接竖屏全屏；状态栏隐藏故不画自定义状态栏
        landscapeRotation.overlayView = nil
        controlView.showsCustomStatusBar = false
        controlView.onFullscreenTap = nil
        controlView.onExitFullscreenTap = { [weak self] in self?.exitPortraitFullscreen() }
    }

    /// 播完循环播放。
    override func playerDidToEnd() {
        session.replay()
    }

    override func configureCell(_ cell: PlayerListCell, at indexPath: IndexPath) {
        // 方形封面按填充裁剪
        cell.coverImageView.contentMode = .scaleAspectFill
    }

    /// 点击播放：先播放，再进入竖屏全屏。
    override func handlePlayTapped(at indexPath: IndexPath) {
        if listPlayback.playingIndexPath != indexPath {
            play(at: indexPath, scrollToTop: false)
        }
        enterPortraitFullscreen()
    }

    /// 微信样式行点击不跳详情。
    override func didSelect(rowAt indexPath: IndexPath) {}
}

// MARK: - 竖屏全屏

private extension TableWeChatViewController {

    /// 进入竖屏全屏：present 黑底宿主页，Host 与全屏控制栏迁入宿主页
    func enterPortraitFullscreen() {
        guard !isPortraitFullscreen, let indexPath = listPlayback.playingIndexPath else { return }
        isPortraitFullscreen = true
        fullscreenIndexPath = indexPath

        // 内联层让位：全屏期间不响应单击、不显示加载圈
        weChatControlView.updateFullscreenMode(true)
        weChatControlView.isHidden = true

        // 全屏按视频比例适配；标题取当前播放行
        session.scalingMode = .aspectFit
        if let index = layoutIndex(for: indexPath) {
            let data = layouts[index].data
            controlView.setTitle(data.title)
            DemoImageLoading.setImage(controlView.coverImageView, urlString: data.thumbnailURL)
        }

        // 先让宿主页加载 view，再迁入 Host 与控制栏，保证转场期间画面跟着上滑
        let hostViewController = PortraitFullscreenHostController()
        hostViewController.modalPresentationStyle = .fullScreen
        hostViewController.loadViewIfNeeded()
        host.attach(to: hostViewController.view)
        controlView.removeFromSuperview()
        controlView.translatesAutoresizingMaskIntoConstraints = false
        hostViewController.view.addSubview(controlView)
        NSLayoutConstraint.activate([
            controlView.leadingAnchor.constraint(equalTo: hostViewController.view.leadingAnchor),
            controlView.trailingAnchor.constraint(equalTo: hostViewController.view.trailingAnchor),
            controlView.topAnchor.constraint(equalTo: hostViewController.view.topAnchor),
            controlView.bottomAnchor.constraint(equalTo: hostViewController.view.bottomAnchor)
        ])
        controlView.updateFullscreenMode(true)
        present(hostViewController, animated: true)
    }

    /// 退出竖屏全屏：dismiss 后把 Host 迁回该行封面，内联控制层复位
    func exitPortraitFullscreen() {
        guard isPortraitFullscreen else { return }
        isPortraitFullscreen = false
        controlView.updateFullscreenMode(false)
        session.scalingMode = .aspectFill
        dismiss(animated: true) { [weak self] in
            guard let self else { return }
            self.controlView.removeFromSuperview()
            if let indexPath = self.fullscreenIndexPath,
               let container = self.listPlaybackManager(self.listPlayback, containerAt: indexPath) {
                self.host.attach(to: container)
            } else {
                self.host.detach()
            }
            self.fullscreenIndexPath = nil
            self.weChatControlView.isHidden = false
            self.weChatControlView.updateFullscreenMode(false)
        }
    }
}

// MARK: - 竖屏全屏宿主（仅本页使用）

/// 竖屏全屏黑底宿主：承接 Host / 控制栏，保持竖屏方向并隐藏状态栏。
private final class PortraitFullscreenHostController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
    }

    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .portrait }
    override var prefersStatusBarHidden: Bool { true }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}
