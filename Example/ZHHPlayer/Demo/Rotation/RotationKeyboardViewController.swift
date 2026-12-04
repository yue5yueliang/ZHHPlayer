//
//  RotationKeyboardViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// 旋转键盘 Demo，对齐 ZFKeyboardViewController。
///
/// 差异点：控制层上叠加一个输入框；转屏开始前收起键盘、转屏完成后重排输入框；
/// 全屏状态下键盘弹出时输入框上移到键盘之上；点击空白处收起键盘。
final class RotationKeyboardViewController: DemoDetailViewController {

    /// 播放容器
    private let containerView = UIView()

    /// 控制层：准备态即显示控制层与加载
    private let controlView: ZHHPlayerControlView = {
        let controlView = ZHHPlayerControlView()
        controlView.prepareShowControlView = true
        controlView.prepareShowLoading = true
        return controlView
    }()

    /// 叠加在控制层上的输入框
    private let textField: UITextField = {
        let textField = UITextField()
        textField.backgroundColor = .white
        textField.placeholder = "Click on the input"
        textField.borderStyle = .roundedRect
        return textField
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "旋转键盘"
        view.backgroundColor = .white
        view.addSubview(containerView)
        controlView.addSubview(textField)
        setupPlayer()
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow(_:)), name: UIResponder.keyboardWillShowNotification, object: nil)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let navBarMaxY = navigationController?.navigationBar.frame.maxY ?? 0
        let width = view.bounds.width
        containerView.frame = CGRect(x: 0, y: navBarMaxY, width: width, height: width * 9 / 16)
        updateTextFieldLayout()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        textField.resignFirstResponder()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .default }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - 播放与键盘

private extension RotationKeyboardViewController {

    /// 创建播放器并配置转屏回调
    func setupPlayer() {
        let manager = ZHHAVPlayerManager()
        player = ZHHPlayerController(playerManager: manager, containerView: containerView)
        player.controlView = controlView

        // 转屏开始前收起键盘，转屏完成后重新排布输入框
        player.orientationWillChange = { [weak self] _, _ in self?.textField.resignFirstResponder() }
        player.orientationDidChanged = { [weak self] _, _ in self?.updateTextFieldLayout() }

        manager.assetURL = DemoMediaCatalog.iPhoneDuoURL
        controlView.showTitle("视频标题", coverURLString: DemoMediaCatalog.videoCover, fullScreenMode: .landscape)
    }

    /// 输入框位于控制层底部居中
    func updateTextFieldLayout() {
        let width: CGFloat = 200
        let height: CGFloat = 35
        textField.frame = CGRect(x: (controlView.bounds.width - width) / 2, y: controlView.bounds.height - height - 60, width: width, height: height)
    }

    /// 键盘弹出：全屏时把输入框抬到键盘上方，避免被遮挡
    @objc func keyboardWillShow(_ notification: Notification) {
        guard player.isFullScreen,
              let frame = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }

        let duration = (notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25
        UIView.animate(withDuration: duration) {
            self.textField.frame.origin.y = self.controlView.bounds.height - frame.height - self.textField.frame.height
        }
    }
}
