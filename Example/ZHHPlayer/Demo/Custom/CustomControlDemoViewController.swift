//
//  CustomControlDemoViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  自定义控制层 Demo：UI 对齐旧版；播放链路已切换。
//

import UIKit
import ZHHPlayer
import SnapKit

/// 自定义控制层 Demo，对齐 ZFCustomControlViewViewController。
///
/// 差异点：使用完整的 `CustomControlView`（顶部标题 / 中央播放 / 底部进度 / 全屏 / 双击 / 捏合），
/// 容器为 16:9 的封面图，点击中央按钮开始播放；提供 Next 按钮切换视频。
final class CustomControlDemoViewController: UIViewController {

    // MARK: - UI

    /// 播放容器：未播放时显示封面
    private let containerView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.backgroundColor = UIColor(white: 0.86, alpha: 1)
        return imageView
    }()

    /// 容器上的播放按钮
    private let playButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "icon_video_play"), for: .normal)
        return button
    }()

    /// 切换下一个视频
    private let changeButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Next", for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .systemBlue
        button.layer.cornerRadius = 8
        return button
    }()

    /// 自定义控制层
    private let controlView = CustomControlView()

    /// 视频地址表
    private let assetURLs = DemoMediaCatalog.normalAssetURLs

    /// 当前播放下标
    private var playIndex = 0

    // MARK: - 播放

    private let session = PlayerSession(engine: AVPlayerManager())
    private lazy var host = PlayerHost(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)

    private var cancelObservation: (() -> Void)?
    private var hasStarted = false

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "自定义控制层"
        view.backgroundColor = .white
        setupUI()
        setupConstraints()
        setupPlayer()
        DemoImageLoading.setImage(containerView, urlString: DemoMediaCatalog.videoCover, placeholder: ZHHUtilities.image(with: UIColor(white: 0.86, alpha: 1), size: CGSize(width: 1, height: 1)))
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

    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}

// MARK: - 搭建

private extension CustomControlDemoViewController {

    /// 添加子视图
    func setupUI() {
        view.addSubview(containerView)
        view.addSubview(changeButton)
        containerView.addSubview(playButton)
        playButton.addTarget(self, action: #selector(playClick), for: .touchUpInside)
        changeButton.addTarget(self, action: #selector(changeClick), for: .touchUpInside)
    }

    /// 约束
    func setupConstraints() {
        containerView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(containerView.snp.width).multipliedBy(9.0 / 16.0)
        }
        playButton.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.size.equalTo(44)
        }
        changeButton.snp.makeConstraints { make in
            make.top.equalTo(containerView.snp.bottom).offset(50)
            make.centerX.equalToSuperview()
            make.size.equalTo(CGSize(width: 100, height: 40))
        }
    }

    /// 创建播放器并接线全屏
    func setupPlayer() {
        host.attach(to: containerView)
        controlView.bind(session: session)

        controlView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(controlView)
        NSLayoutConstraint.activate([
            controlView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            controlView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            controlView.topAnchor.constraint(equalTo: containerView.topAnchor),
            controlView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        controlView.isHidden = true

        landscapeRotation.overlayView = controlView
        controlView.onFullscreenTap = { [weak self] in
            guard let self else { return }
            if self.landscapeRotation.isFullscreen {
                self.landscapeRotation.exit()
            } else {
                self.landscapeRotation.enter()
            }
        }
        landscapeRotation.onFullscreenChanged = { [weak self] isFullscreen in
            self?.controlView.updateFullscreenMode(isFullscreen)
        }

        cancelObservation = session.observe { [weak self] event in
            guard let self, case let .stateChanged(state) = event, case .ended = state else { return }
            let next = self.playIndex + 1
            if self.assetURLs.indices.contains(next) {
                self.loadMedia(at: next)
            } else {
                self.session.stop()
            }
        }
    }

    /// 播放第一条
    @objc func playClick() {
        playButton.isHidden = true
        controlView.isHidden = false
        hasStarted = true
        loadMedia(at: 0)
    }

    /// 切换到下一条（到末尾回到第一条）
    @objc func changeClick() {
        guard hasStarted else { return }
        let next = (playIndex + 1) % max(assetURLs.count, 1)
        loadMedia(at: next)
    }

    /// 加载指定下标
    func loadMedia(at index: Int) {
        guard assetURLs.indices.contains(index) else { return }
        playIndex = index
        let title = index == 0 ? "Custom ControlView" : "Custom ControlView \(index + 1)"
        session.load(PlayerMedia(url: assetURLs[index], title: title))
        controlView.setTitle(title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: DemoMediaCatalog.videoCover, placeholder: ZHHUtilities.image(with: UIColor(white: 0.86, alpha: 1), size: CGSize(width: 1, height: 1)))
        session.play()
    }
}
