//
//  ADPlayerViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  前贴广告 Demo：UI 对齐旧版；播放链路为（单 Host 顺序加载广告 → 正片）。
//

import UIKit
import ZHHPlayer

/// 前贴广告 Demo，对齐 ZFADViewController。
///
/// 差异点：一个 `PlayerSession` / `PlayerHost` 先播广告（`ADControlView`），
/// 跳过或播完后换上 `PlayerControlView` 并加载正片；退到后台继续播放。
final class ADPlayerViewController: UIViewController {

    // MARK: - UI

    /// 播放容器：未播放时显示封面
    private let containerView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.backgroundColor = UIColor(white: 0.86, alpha: 1)
        return imageView
    }()

    /// 广告控制层
    private lazy var adControlView: ADControlView = {
        let view = ADControlView()
        view.skipCallback = { [weak self] in self?.playMainContent() }
        view.fullScreenCallback = { [weak self] in
            guard let self else { return }
            if self.landscapeRotation.isFullscreen {
                self.landscapeRotation.exit()
            } else {
                self.landscapeRotation.enter()
            }
        }
        return view
    }()

    // MARK: - 播放（单会话顺序：广告 → 正片）

    private let session = PlayerSession(
        engine: AVPlayerManager(),
        configuration: PlayerConfiguration(pauseWhenAppResignActive: false)
    )
    private lazy var host = PlayerHost(session: session)
    private lazy var mainControlView = PlayerControlView(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)

    /// 当前是否仍在广告阶段
    private var isPlayingAd = true

    private var cancelObservation: (() -> Void)?

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "广告"
        view.backgroundColor = .white
        view.addSubview(containerView)
        DemoImageLoading.setImage(containerView, urlString: DemoMediaCatalog.videoCover, placeholder: ZHHUtilities.image(with: UIColor(white: 0.86, alpha: 1), size: CGSize(width: 1, height: 1)))
        setupPlayer()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let navBarMaxY = navigationController?.navigationBar.frame.maxY ?? view.safeAreaInsets.top
        let width = view.bounds.width
        containerView.frame = CGRect(x: 0, y: navBarMaxY, width: width, height: width * 9 / 16)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            if landscapeRotation.isFullscreen {
                landscapeRotation.exit(animated: false)
            }
            session.stop()
        }
    }

    deinit {
        cancelObservation?()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .default }
    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}

// MARK: - 播放

private extension ADPlayerViewController {

    /// 创建播放器：初始为广告 + 广告控制层
    func setupPlayer() {
        host.attach(to: containerView)

        adControlView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(adControlView)
        NSLayoutConstraint.activate([
            adControlView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            adControlView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            adControlView.topAnchor.constraint(equalTo: containerView.topAnchor),
            adControlView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        adControlView.bind(session: session)

        landscapeRotation.overlayView = adControlView
        landscapeRotation.onFullscreenChanged = { [weak self] isFullscreen in
            guard let self else { return }
            if self.isPlayingAd {
                self.adControlView.updateFullscreenSelected(isFullscreen)
            } else {
                self.mainControlView.updateFullscreenMode(isFullscreen)
            }
        }
        landscapeRotation.onLockChanged = { [weak self] locked in
            guard let self, !self.isPlayingAd else { return }
            self.mainControlView.updateLockedScreen(locked)
        }

        cancelObservation = session.observe { [weak self] event in
            guard let self, case let .stateChanged(state) = event, case .ended = state else { return }
            if self.isPlayingAd {
                self.playMainContent()
            } else {
                self.session.stop()
            }
        }

        session.load(PlayerMedia(url: DemoMediaCatalog.adURL, title: "广告"))
        session.play()
    }

    /// 切换到正片：换控制层、加载正片并播放
    func playMainContent() {
        guard isPlayingAd else { return }
        isPlayingAd = false

        adControlView.removeFromSuperview()
        cancelObservation?()

        mainControlView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(mainControlView)
        NSLayoutConstraint.activate([
            mainControlView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            mainControlView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            mainControlView.topAnchor.constraint(equalTo: containerView.topAnchor),
            mainControlView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])

        landscapeRotation.overlayView = mainControlView
        mainControlView.onFullscreenTap = { [weak self] in self?.landscapeRotation.enter() }
        mainControlView.onExitFullscreenTap = { [weak self] in self?.landscapeRotation.exit() }
        mainControlView.onLockTap = { [weak self] locked in self?.landscapeRotation.updateLockedScreen(locked) }
        if landscapeRotation.isFullscreen {
            mainControlView.updateFullscreenMode(true)
        }

        cancelObservation = session.observe { [weak self] event in
            guard let self, case let .stateChanged(state) = event, case .ended = state else { return }
            self.session.stop()
        }

        let title = "iPhone Duo"
        session.scalingMode = .aspectFit
        session.load(PlayerMedia(url: DemoMediaCatalog.macBruceURL, title: title))
        mainControlView.setTitle(title)
        DemoImageLoading.setImage(mainControlView.coverImageView, urlString: DemoMediaCatalog.videoCover)
        session.play()
    }
}
