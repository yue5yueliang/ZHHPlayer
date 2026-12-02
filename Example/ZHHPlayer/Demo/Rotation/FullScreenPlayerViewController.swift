//
//  FullScreenPlayerViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  Present 横屏全屏页：UI / 流程对齐旧版；播放已切换。
//

import UIKit
import ZHHPlayer

/// 以横屏全屏 present 的播放页，对齐 ZFFullScreenViewController。
///
/// 进入时先转到横屏再起播；退出只走返回：先退出全屏、停止、再关闭。
final class FullScreenPlayerViewController: UIViewController {

    // MARK: - 播放

    private let session = PlayerSession(engine: AVPlayerManager())
    private lazy var host = PlayerHost(session: session)
    private lazy var controlView = PlayerControlView(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        controlView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(controlView)
        NSLayoutConstraint.activate([
            controlView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controlView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            controlView.topAnchor.constraint(equalTo: view.topAnchor),
            controlView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.attach(to: view)

        landscapeRotation.overlayView = controlView
        controlView.onExitFullscreenTap = { [weak self] in self?.close() }
        controlView.onFullscreenTap = { [weak self] in self?.landscapeRotation.enter() }
        controlView.onLockTap = { [weak self] locked in self?.landscapeRotation.updateLockedScreen(locked) }
        landscapeRotation.onFullscreenChanged = { [weak self] isFullscreen in
            self?.controlView.updateFullscreenMode(isFullscreen)
        }
        landscapeRotation.onLockChanged = { [weak self] locked in
            self?.controlView.updateLockedScreen(locked)
        }

        // 先转屏，再设地址，避免首帧在竖屏坐标系下布局后再旋转
        landscapeRotation.enter(animated: false)
        controlView.updateFullscreenMode(true)

        let title = "全屏播放"
        session.load(PlayerMedia(url: DemoMediaCatalog.iPhoneDuoURL, title: title))
        controlView.setTitle(title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: DemoMediaCatalog.videoCover)
        session.play()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersStatusBarHidden: Bool { false }
    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .landscapeRight }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed || isMovingFromParent {
            session.stop()
        }
    }

    // MARK: - 私有

    /// 返回：先退全屏，再停播，最后关闭
    private func close() {
        landscapeRotation.exit(animated: false) { [weak self] in
            guard let self else { return }
            self.session.stop()
            self.dismiss(animated: false)
        }
    }
}
