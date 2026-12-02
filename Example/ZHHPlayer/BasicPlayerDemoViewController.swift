//
//  BasicPlayerDemoViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  普通播放页：切源 / 下一条 / 画中画 / Push 列表。
//

import UIKit
import ZHHPlayer

final class BasicPlayerDemoViewController: UIViewController {
    private let playerContainer = UIView()
    private let engine = AVPlayerManager()
    private lazy var session = PlayerSession(engine: engine)
    private lazy var host = PlayerHost(session: session)
    private lazy var controlView = PlayerControlView(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)
    private lazy var smallFloatWindowManager = SmallFloatWindowManager(host: host)
    private lazy var pictureInPicture = PictureInPictureManager(engine: engine)

    /// 连播地址表（与旧普通播放一致）
    private let assetURLs = DemoMediaCatalog.normalAssetURLs
    /// 当前连播下标
    private var playIndex = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "普通播放"
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Push", style: .plain, target: self, action: #selector(pushListDemo))
        configurePlayer()
        configureActions()
        loadDemoMedia(at: 0)
    }

    private func configurePlayer() {
        playerContainer.backgroundColor = .black
        playerContainer.translatesAutoresizingMaskIntoConstraints = false
        controlView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(playerContainer)
        playerContainer.addSubview(controlView)
        NSLayoutConstraint.activate([
            playerContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            playerContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            playerContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            playerContainer.heightAnchor.constraint(equalTo: playerContainer.widthAnchor, multiplier: 9.0 / 16.0),
            controlView.leadingAnchor.constraint(equalTo: playerContainer.leadingAnchor),
            controlView.trailingAnchor.constraint(equalTo: playerContainer.trailingAnchor),
            controlView.topAnchor.constraint(equalTo: playerContainer.topAnchor),
            controlView.bottomAnchor.constraint(equalTo: playerContainer.bottomAnchor)
        ])
        host.attach(to: playerContainer)

        // 控制栏随全屏容器迁移，避免画面进全屏后控制栏留在原位。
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

        // 播完自动下一条（最后一条则停）
        _ = session.observe { [weak self] event in
            guard let self, case let .stateChanged(state) = event, case .ended = state else { return }
            self.playNextIfPossible()
        }

        pictureInPicture.onStartFailed = { message in
            print("PictureInPicture: \(message)")
        }
    }

    private func configureActions() {
        // 画面模式
        let scalingControl = UISegmentedControl(items: ["适应", "填充", "拉伸"])
        scalingControl.selectedSegmentIndex = 0
        scalingControl.addTarget(self, action: #selector(scalingChanged(_:)), for: .valueChanged)

        // 分区操作：双列轻量按钮，避免整宽实心胶囊
        let playbackRow = makeActionRow(buttons: [
            makeActionButton(title: "切换视频", symbol: "arrow.triangle.2.circlepath", action: #selector(changeVideo)),
            makeActionButton(title: "下一条", symbol: "forward.end", action: #selector(playNextTapped))
        ])
        let windowRow = makeActionRow(buttons: [
            makeActionButton(title: "全屏", symbol: "arrow.up.left.and.arrow.down.right", action: #selector(enterFullscreen)),
            makeActionButton(title: "小窗", symbol: "pip.enter", action: #selector(showFloatWindow))
        ])
        let extraRow = makeActionRow(buttons: [
            makeActionButton(title: "画中画", symbol: "rectangle.on.rectangle", action: #selector(startPictureInPicture)),
            makeActionButton(title: "列表自动播", symbol: "list.bullet", action: #selector(showListDemo), emphasized: true)
        ])

        let panel = UIStackView(arrangedSubviews: [
            makeSectionLabel("画面"),
            scalingControl,
            makeSectionLabel("播放"),
            playbackRow,
            makeSectionLabel("窗口"),
            windowRow,
            makeSectionLabel("列表"),
            extraRow
        ])
        panel.axis = .vertical
        panel.spacing = 10
        panel.setCustomSpacing(16, after: scalingControl)
        panel.setCustomSpacing(16, after: playbackRow)
        panel.setCustomSpacing(16, after: windowRow)
        panel.translatesAutoresizingMaskIntoConstraints = false

        let card = UIView()
        card.backgroundColor = .secondarySystemBackground
        card.layer.cornerRadius = 16
        card.layer.cornerCurve = .continuous
        card.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(panel)
        view.addSubview(card)

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            card.topAnchor.constraint(equalTo: playerContainer.bottomAnchor, constant: 20),
            panel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            panel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            panel.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            panel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
    }

    /// 按连播表加载指定下标；标题与旧普通播放对齐。
    private func loadDemoMedia(at index: Int) {
        guard assetURLs.indices.contains(index) else { return }
        playIndex = index
        let url = assetURLs[index]
        let title = index == 0 ? "iPhone Duo" : "视频标题\(index)"
        session.load(PlayerMedia(url: url, title: title))
        controlView.setTitle(title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: DemoMediaCatalog.videoCover)
        session.play()
    }

    /// 分区小标题
    private func makeSectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text.uppercased()
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = .secondaryLabel
        return label
    }

    /// 双列等宽操作行
    private func makeActionRow(buttons: [UIButton]) -> UIStackView {
        let row = UIStackView(arrangedSubviews: buttons)
        row.axis = .horizontal
        row.spacing = 10
        row.distribution = .fillEqually
        return row
    }

    /// 轻量描边按钮；`emphasized` 用于主入口略加强调
    private func makeActionButton(title: String, symbol: String, action: Selector, emphasized: Bool = false) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.image = UIImage(systemName: symbol)
        configuration.imagePlacement = .leading
        configuration.imagePadding = 6
        configuration.baseForegroundColor = emphasized ? .white : .label
        configuration.background.backgroundColor = emphasized ? .systemBlue : .tertiarySystemFill
        configuration.background.cornerRadius = 12
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 14, weight: .medium)
            return outgoing
        }
        let button = UIButton(configuration: configuration)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    @objc private func scalingChanged(_ control: UISegmentedControl) {
        switch control.selectedSegmentIndex {
        case 1: session.scalingMode = .aspectFill
        case 2: session.scalingMode = .fill
        default: session.scalingMode = .aspectFit
        }
    }

    /// 切换到 AirPods HLS（对齐旧 Change video）
    @objc private func changeVideo() {
        let title = "AirPods"
        session.load(PlayerMedia(url: DemoMediaCatalog.airPodsURL, title: title))
        controlView.setTitle(title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: DemoMediaCatalog.videoCover)
        session.play()
    }

    @objc private func playNextTapped() { playNextIfPossible() }

    /// 有下一条则播放；否则忽略（播完回调里则停在 ended）
    private func playNextIfPossible() {
        let next = playIndex + 1
        guard assetURLs.indices.contains(next) else { return }
        loadDemoMedia(at: next)
    }

    @objc private func enterFullscreen() { landscapeRotation.enter() }

    @objc private func showFloatWindow() { smallFloatWindowManager.show(in: view) }

    @objc private func startPictureInPicture() {
        if pictureInPicture.isActive {
            pictureInPicture.stop()
        } else {
            session.play()
            pictureInPicture.start()
        }
    }

    /// 右上角 Push：进入 点击播放列表
    @objc private func pushListDemo() {
        navigationController?.pushViewController(ClickPlayListViewController(), animated: true)
    }

    @objc private func showListDemo() {
        navigationController?.pushViewController(ListAutoPlayDemoViewController(), animated: true)
    }
}
