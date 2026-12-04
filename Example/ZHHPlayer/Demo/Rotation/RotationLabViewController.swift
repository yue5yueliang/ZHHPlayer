//
//  RotationLabViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  全屏与旋转实验室：UI 对齐旧版；播放链路为（PlayerSession / PlayerControlView / LandscapeRotationManager）。
//

import UIKit
import ZHHPlayer
import SnapKit

/// 全屏与旋转实验室：合并横竖全屏按钮、键盘避让、Present 横屏全屏页。
final class RotationLabViewController: UIViewController {

    // MARK: - UI（与旧版一致）

    /// 播放容器
    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .black
        return view
    }()

    /// 叠加在控制层上的输入框（验键盘与转屏）
    private let textField: UITextField = {
        let textField = UITextField()
        textField.backgroundColor = .white
        textField.placeholder = "点这里输入，再试转屏 / 全屏键盘"
        textField.borderStyle = .roundedRect
        textField.font = .systemFont(ofSize: 14)
        return textField
    }()

    /// 操作按钮
    private lazy var landscapeButton = Self.makeButton(title: "横屏全屏")
    private lazy var portraitButton = Self.makeButton(title: "竖屏全屏")
    private lazy var presentButton = Self.makeButton(title: "Present 横屏页")

    /// 说明
    private let hintLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.text = "横屏/竖屏：当前页内旋转；Present：独立横屏页（对齐「全屏播放」）。转屏前会收起键盘。"
        return label
    }()

    // MARK: - 播放

    private let session = PlayerSession(engine: AVPlayerManager())
    private lazy var host = PlayerHost(session: session)
    private lazy var controlView = PlayerControlView(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)

    /// 是否处于页内竖屏全屏（present 黑底页承载）
    private var isPortraitFullscreen = false

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "全屏与旋转"
        view.backgroundColor = .systemBackground
        setupUI()
        setupConstraints()
        setupPlayer()
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow(_:)), name: UIResponder.keyboardWillShowNotification, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateTextFieldLayout()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        textField.resignFirstResponder()
    }

    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            if landscapeRotation.isFullscreen {
                landscapeRotation.exit(animated: false)
            }
            if isPortraitFullscreen {
                // 宿主 dismiss 由导航返回时一并处理；此处只复位标记与停播
                isPortraitFullscreen = false
            }
            session.stop()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - 搭建

private extension RotationLabViewController {

    /// 添加子视图
    func setupUI() {
        view.addSubview(containerView)
        view.addSubview(landscapeButton)
        view.addSubview(portraitButton)
        view.addSubview(presentButton)
        view.addSubview(hintLabel)
        controlView.addSubview(textField)

        landscapeButton.addTarget(self, action: #selector(landscapeClick), for: .touchUpInside)
        portraitButton.addTarget(self, action: #selector(portraitClick), for: .touchUpInside)
        presentButton.addTarget(self, action: #selector(presentFullScreen), for: .touchUpInside)
    }

    /// 约束
    func setupConstraints() {
        containerView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(containerView.snp.width).multipliedBy(9.0 / 16.0)
        }
        landscapeButton.snp.makeConstraints { make in
            make.top.equalTo(containerView.snp.bottom).offset(20)
            make.leading.equalToSuperview().offset(16)
            make.height.equalTo(40)
        }
        portraitButton.snp.makeConstraints { make in
            make.centerY.equalTo(landscapeButton)
            make.leading.equalTo(landscapeButton.snp.trailing).offset(12)
            make.width.height.equalTo(landscapeButton)
        }
        presentButton.snp.makeConstraints { make in
            make.centerY.equalTo(landscapeButton)
            make.leading.equalTo(portraitButton.snp.trailing).offset(12)
            make.trailing.equalToSuperview().inset(16)
            make.width.height.equalTo(landscapeButton)
        }
        hintLabel.snp.makeConstraints { make in
            make.top.equalTo(landscapeButton.snp.bottom).offset(16)
            make.leading.trailing.equalToSuperview().inset(16)
        }
    }

    /// 圆角操作按钮
    static func makeButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        button.backgroundColor = .systemBlue
        button.layer.cornerRadius = 8
        return button
    }

    /// 创建播放器并接线全屏
    func setupPlayer() {
        controlView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(controlView)
        NSLayoutConstraint.activate([
            controlView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            controlView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            controlView.topAnchor.constraint(equalTo: containerView.topAnchor),
            controlView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        host.attach(to: containerView)

        landscapeRotation.overlayView = controlView
        wireInlineFullscreenCallbacks()

        landscapeRotation.onFullscreenChanged = { [weak self] isFullscreen in
            guard let self else { return }
            self.textField.resignFirstResponder()
            self.controlView.updateFullscreenMode(isFullscreen)
            self.updateTextFieldLayout()
        }
        landscapeRotation.onLockChanged = { [weak self] locked in
            self?.controlView.updateLockedScreen(locked)
        }

        let title = "旋转实验室"
        session.load(PlayerMedia(url: DemoMediaCatalog.iPhoneDuoURL, title: title))
        controlView.setTitle(title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: DemoMediaCatalog.videoCover)
        session.play()
    }

    /// 小窗态：全屏按钮进横屏；竖屏全屏由按钮触发
    func wireInlineFullscreenCallbacks() {
        controlView.onFullscreenTap = { [weak self] in
            self?.textField.resignFirstResponder()
            self?.landscapeRotation.enter()
        }
        controlView.onExitFullscreenTap = { [weak self] in
            guard let self else { return }
            if self.isPortraitFullscreen {
                self.exitPortraitFullscreen()
            } else {
                self.landscapeRotation.exit()
            }
        }
        controlView.onLockTap = { [weak self] locked in
            self?.landscapeRotation.updateLockedScreen(locked)
        }
    }

    /// 输入框落在控制层底部居中
    func updateTextFieldLayout() {
        let width: CGFloat = min(260, controlView.bounds.width - 32)
        let height: CGFloat = 36
        guard controlView.bounds.width > 0 else { return }
        textField.frame = CGRect(x: (controlView.bounds.width - width) / 2, y: controlView.bounds.height - height - 56, width: width, height: height)
    }
}

// MARK: - 操作

private extension RotationLabViewController {

    /// 横屏全屏
    @objc func landscapeClick() {
        textField.resignFirstResponder()
        guard !isPortraitFullscreen else { return }
        landscapeRotation.enter()
    }

    /// 竖屏全屏：当前暂无竖屏旋转管理器，用 present 全屏竖屏页承载同一 Host / 控制栏
    @objc func portraitClick() {
        textField.resignFirstResponder()
        guard !isPortraitFullscreen, !landscapeRotation.isFullscreen else { return }
        enterPortraitFullscreen()
    }

    /// Present 独立横屏全屏页
    @objc func presentFullScreen() {
        textField.resignFirstResponder()
        let fullScreen = FullScreenPlayerViewController()
        fullScreen.modalPresentationStyle = .fullScreen
        present(fullScreen, animated: false)
    }

    /// 全屏时键盘弹出，抬高输入框
    @objc func keyboardWillShow(_ notification: Notification) {
        let inFullscreen = landscapeRotation.isFullscreen || isPortraitFullscreen
        guard inFullscreen,
              let frame = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
        let duration = (notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25
        UIView.animate(withDuration: duration) {
            self.textField.frame.origin.y = self.controlView.bounds.height - frame.height - self.textField.frame.height - 8
        }
    }

    /// 进入竖屏全屏（同文件内私有宿主 VC，不新建业务页）
    func enterPortraitFullscreen() {
        let hostVC = PortraitFullscreenHostController()
        hostVC.modalPresentationStyle = .fullScreen
        isPortraitFullscreen = true
        present(hostVC, animated: true) { [weak self] in
            guard let self, let presented = self.presentedViewController as? PortraitFullscreenHostController else { return }
            self.host.attach(to: presented.view)
            self.controlView.removeFromSuperview()
            self.controlView.translatesAutoresizingMaskIntoConstraints = true
            self.controlView.frame = presented.view.bounds
            self.controlView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            presented.view.addSubview(self.controlView)
            self.controlView.updateFullscreenMode(true)
            self.updateTextFieldLayout()
        }
    }

    /// 退出竖屏全屏，控制栏挂回小窗容器
    func exitPortraitFullscreen() {
        guard isPortraitFullscreen else { return }
        isPortraitFullscreen = false
        controlView.updateFullscreenMode(false)
        controlView.removeFromSuperview()
        controlView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(controlView)
        NSLayoutConstraint.activate([
            controlView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            controlView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            controlView.topAnchor.constraint(equalTo: containerView.topAnchor),
            controlView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        host.attach(to: containerView)
        landscapeRotation.overlayView = controlView
        wireInlineFullscreenCallbacks()
        dismiss(animated: true) { [weak self] in
            self?.updateTextFieldLayout()
        }
    }
}

// MARK: - 竖屏全屏宿主（仅本页使用）

/// 竖屏全屏黑底宿主：承接 Host / 控制栏，保持竖屏方向。
private final class PortraitFullscreenHostController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
    }

    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .portrait }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}
