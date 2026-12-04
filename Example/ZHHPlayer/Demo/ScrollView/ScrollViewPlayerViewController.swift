//
//  ScrollViewPlayerViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  UIScrollView 内固定容器播放 + 小窗：UI 对齐旧版；播放链路已切换。
//

import UIKit
import ZHHPlayer

/// UIScrollView 内固定容器播放 + 小窗，对齐 ZFScrollViewViewController。
///
/// 差异点：容器固定在内容 y=900 的位置（内容总高 3000），首屏看不到播放器，需要向下滚动；
/// 不自动播放，点击容器中央按钮才播放；播放后滚出屏幕不停止，而是缩到右下角小窗继续播放。
final class ScrollViewPlayerViewController: UIViewController {

    // MARK: - UI

    /// 滚动容器
    private let scrollView = UIScrollView()

    /// 播放容器：未播放时显示封面
    private let containerView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.backgroundColor = .black
        return imageView
    }()

    /// 容器中央的播放按钮
    private let playButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "icon_video_play"), for: .normal)
        return button
    }()

    /// 提示：向下滚动
    private let hintLabel: UILabel = {
        let label = UILabel()
        label.text = "向下滚动到播放器，点击播放后再滚出屏幕观察小窗"
        label.font = .systemFont(ofSize: 14)
        label.textColor = .darkGray
        label.numberOfLines = 0
        label.textAlignment = .center
        return label
    }()

    // MARK: - 播放

    private let session = PlayerSession(engine: AVPlayerManager(), configuration: PlayerConfiguration(autoplay: false))
    private lazy var host = PlayerHost(session: session)
    private lazy var controlView = PlayerControlView(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)
    private lazy var smallFloatWindowManager = SmallFloatWindowManager(host: host)

    /// 是否已开始播放（未播放时不处理小窗）
    private var hasStarted = false

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "UIScrollView样式"
        view.backgroundColor = .white
        setupUI()
        setupPlayer()
        DemoImageLoading.setImage(containerView, urlString: DemoMediaCatalog.videoCover)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scrollView.frame = view.bounds
        scrollView.contentSize = CGSize(width: view.bounds.width, height: 3000)

        // 容器固定在内容 y=900，16:9
        let width = view.bounds.width
        containerView.frame = CGRect(x: 0, y: 900, width: width, height: width * 9 / 16)
        playButton.frame = CGRect(x: (containerView.bounds.width - 44) / 2, y: (containerView.bounds.height - 44) / 2, width: 44, height: 44)
        hintLabel.frame = CGRect(x: 20, y: 120, width: width - 40, height: 60)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            if landscapeRotation.isFullscreen {
                landscapeRotation.exit(animated: false)
            }
            smallFloatWindowManager.hide()
            session.stop()
        }
    }

    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}

// MARK: - 搭建

private extension ScrollViewPlayerViewController {

    /// 添加子视图并绑定事件
    func setupUI() {
        scrollView.delegate = self
        view.addSubview(scrollView)
        scrollView.addSubview(hintLabel)
        scrollView.addSubview(containerView)
        containerView.addSubview(playButton)
        playButton.addTarget(self, action: #selector(playClick), for: .touchUpInside)
    }

    /// 创建播放器并接线全屏 / 小窗
    func setupPlayer() {
        landscapeRotation.overlayView = controlView
        controlView.onFullscreenTap = { [weak self] in self?.landscapeRotation.enter() }
        controlView.onExitFullscreenTap = { [weak self] in self?.landscapeRotation.exit() }
        controlView.onLockTap = { [weak self] locked in self?.landscapeRotation.updateLockedScreen(locked) }
        landscapeRotation.onFullscreenChanged = { [weak self] isFullscreen in
            self?.controlView.updateFullscreenMode(isFullscreen)
        }
        landscapeRotation.onLockChanged = { [weak self] locked in
            self?.controlView.updateLockedScreen(locked)
        }

        // 小窗关闭后迁回容器并恢复控制层
        smallFloatWindowManager.onVisibilityChanged = { [weak self] visible in
            guard let self, !visible else { return }
            self.attachOverlay(to: self.containerView)
        }
    }

    /// 点击播放：挂载 Host / 控制层并起播
    @objc func playClick() {
        playButton.isHidden = true
        hasStarted = true

        host.attach(to: containerView)
        attachOverlay(to: containerView)

        let title = "UIScrollView播放"
        session.load(PlayerMedia(url: DemoMediaCatalog.macBruceURL, title: title))
        controlView.setTitle(title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: DemoMediaCatalog.videoCover)
        session.play()
    }

    /// 将控制层铺满容器（小窗 / 容器切换时复用）
    func attachOverlay(to container: UIView) {
        controlView.removeFromSuperview()
        controlView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(controlView)
        NSLayoutConstraint.activate([
            controlView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            controlView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            controlView.topAnchor.constraint(equalTo: container.topAnchor),
            controlView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }

    /// 按容器相对 scrollView 可视区的占比决定进 / 出小窗
    func updateFloatForVisibility() {
        guard hasStarted, !landscapeRotation.isFullscreen else { return }

        let viewport = scrollView.bounds
        let frame = containerView.convert(containerView.bounds, to: scrollView)
        let visible = Self.visibleRatio(frame: frame, viewport: viewport)
        let disappear = 1 - visible

        if disappear >= 1 {
            guard !smallFloatWindowManager.isVisible else { return }
            let screen = UIScreen.main.bounds
            let width = screen.width / 2
            let height = width * 9 / 16
            smallFloatWindowManager.show(in: view, size: CGSize(width: width, height: height), margin: 20)
            if let floatContainer = host.containerView {
                attachOverlay(to: floatContainer)
            }
        } else if smallFloatWindowManager.isVisible {
            smallFloatWindowManager.hide(attachTo: containerView)
            attachOverlay(to: containerView)
        }
    }

    /// 计算 frame 在 viewport 内的面积交叠比
    static func visibleRatio(frame: CGRect, viewport: CGRect) -> CGFloat {
        guard frame.width > 0, frame.height > 0 else { return 0 }
        let visible = frame.intersection(viewport)
        guard !visible.isNull else { return 0 }
        return max(0, visible.width * visible.height / (frame.width * frame.height))
    }
}

// MARK: - UIScrollViewDelegate

extension ScrollViewPlayerViewController: UIScrollViewDelegate {

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateFloatForVisibility()
    }
}
