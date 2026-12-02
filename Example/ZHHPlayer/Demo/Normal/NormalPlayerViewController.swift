//
//  NormalPlayerViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import AVKit
import ZHHPlayer
import SnapKit

/// 普通容器播放 Demo，对齐 ZFNormalViewController。
///
/// 差异点：容器是 16:9 封面图，中央播放按钮开始播放第一条；`assetURLs` 连播，播完自动下一条并更新标题，
/// 最后一条播完停止；提供 Change video（切到 AirPods m3u8）、Next、画中画按钮；
/// 退到后台继续播放（`pauseWhenAppResignActive = false`）；右上角 Push 进入点击播放列表。
final class NormalPlayerViewController: DemoDetailViewController {

    // MARK: - 属性

    /// 播放地址序列
    private let assetURLs: [URL]

    /// 控制层：5 秒自动隐藏、0.5 秒淡出、准备态显示加载
    private let controlView: ZHHPlayerControlView = {
        let controlView = ZHHPlayerControlView()
        controlView.autoHiddenTimeInterval = 5
        controlView.autoFadeTimeInterval = 0.5
        controlView.prepareShowLoading = true
        controlView.prepareShowControlView = false
        controlView.showCustomStatusBar = true
        return controlView
    }()

    /// 播放器容器：未播放时显示封面
    private let containerView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.setImage(withURLString: DemoMediaCatalog.videoCover, placeholder: ZHHUtilities.image(with: UIColor(white: 0.86, alpha: 1), size: CGSize(width: 1, height: 1)))
        return imageView
    }()

    /// 容器中央的播放按钮
    private let playButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "icon_video_play"), for: .normal)
        return button
    }()

    /// 切换到 AirPods 视频
    private let changeButton = NormalPlayerViewController.makeTextButton(title: "Change video")

    /// 下一条
    private let nextButton = NormalPlayerViewController.makeTextButton(title: "Next")

    /// 画中画
    private let pipButton = NormalPlayerViewController.makeTextButton(title: "开启画中画")

    /// 画中画控制器，需要强引用才不会立即释放
    private var pipController: AVPictureInPictureController?

    // MARK: - 初始化

    /// 指定地址序列
    init(assetURLs: [URL] = DemoMediaCatalog.normalAssetURLs) {
        self.assetURLs = assetURLs
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "普通样式,画中画"
        view.backgroundColor = .white
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Push", style: .plain, target: self, action: #selector(pushNewViewController))
        setupUI()
        setupConstraints()
        setupPlayer()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .default }

    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .none }
}

// MARK: - 布局

private extension NormalPlayerViewController {

    /// 添加子视图并绑定事件
    func setupUI() {
        view.addSubview(containerView)
        containerView.addSubview(playButton)
        view.addSubview(changeButton)
        view.addSubview(nextButton)
        view.addSubview(pipButton)

        playButton.addTarget(self, action: #selector(playClick), for: .touchUpInside)
        changeButton.addTarget(self, action: #selector(changeVideo), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextClick), for: .touchUpInside)
        pipButton.addTarget(self, action: #selector(pipClick), for: .touchUpInside)
    }

    /// 约束：16:9 容器 + 三个竖排按钮，间距 50
    func setupConstraints() {
        containerView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide)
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
            make.size.equalTo(CGSize(width: 100, height: 30))
        }
        nextButton.snp.makeConstraints { make in
            make.top.equalTo(changeButton.snp.bottom).offset(50)
            make.centerX.equalToSuperview()
            make.size.equalTo(CGSize(width: 100, height: 30))
        }
        pipButton.snp.makeConstraints { make in
            make.top.equalTo(nextButton.snp.bottom).offset(50)
            make.centerX.equalToSuperview()
            make.size.equalTo(CGSize(width: 100, height: 30))
        }
    }

    /// 创建文字按钮
    static func makeTextButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        return button
    }
}

// MARK: - 播放

private extension NormalPlayerViewController {

    /// 创建播放器并配置回调（对应 ZF setupPlayer）
    func setupPlayer() {
        let manager = ZHHAVPlayerManager()
        manager.shouldAutoPlay = true

        player = ZHHPlayerController(playerManager: manager, containerView: containerView)
        player.controlView = controlView

        // 退到后台继续播放（配合画中画）
        player.pauseWhenAppResignActive = false

        // 播完：有下一条则自动播放并更新标题，否则停止
        player.playerDidToEnd = { [weak self] _ in
            guard let self else { return }
            if !self.player.isLastAssetURL {
                self.player.playTheNext()
                self.controlView.showTitle("视频标题\(self.player.currentPlayIndex)", coverURLString: DemoMediaCatalog.videoCover, fullScreenMode: .landscape)
            } else {
                self.player.stop()
            }
        }

        player.assetURLs = assetURLs
        player.playTheIndex(0)
        controlView.showTitle("iPhone Duo", coverURLString: DemoMediaCatalog.videoCover, fullScreenMode: .automatic)
    }

    /// 播放第一条
    @objc func playClick() {
        player.playTheIndex(0)
        controlView.showTitle("视频标题", coverURLString: DemoMediaCatalog.videoCover, fullScreenMode: .automatic)
    }

    /// 切换到 AirPods HLS
    @objc func changeVideo() {
        player.assetURL = DemoMediaCatalog.airPodsURL
        controlView.showTitle("AirPods", coverURLString: DemoMediaCatalog.videoCover, fullScreenMode: .automatic)
    }

    /// 下一条
    @objc func nextClick() {
        guard !player.isLastAssetURL else { return }
        player.playTheNext()
        controlView.showTitle("视频标题\(player.currentPlayIndex)", coverURLString: DemoMediaCatalog.videoCover, fullScreenMode: .automatic)
    }

    /// 开启画中画：需要延迟启动，否则可能失败
    @objc func pipClick() {
        guard AVPictureInPictureController.isPictureInPictureSupported(),
              let manager = player.currentPlayerManager as? ZHHAVPlayerManager,
              let layer = manager.avPlayerLayer else { return }

        pipController = AVPictureInPictureController(playerLayer: layer)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.pipController?.startPictureInPicture()
        }
    }

    /// 右上角 Push：进入点击播放列表
    @objc func pushNewViewController() {
        navigationController?.pushViewController(TableClickPlayViewController(), animated: true)
    }
}
