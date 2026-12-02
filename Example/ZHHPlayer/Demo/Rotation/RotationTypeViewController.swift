//
//  RotationTypeViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer
import SnapKit

/// 旋转类型 Demo，对齐 ZFRotationViewController。
///
/// 差异点：视频自动播放，下方两个按钮分别触发两种全屏：
/// 横屏按钮把 `fullScreenMode` 设为 `.landscape` 并旋转到 `landscapeRight`；
/// 竖屏按钮把 `fullScreenMode` 设为 `.portrait` 并进入竖屏全屏。
final class RotationTypeViewController: DemoDetailViewController {

    /// 播放容器
    private let containerView = UIView()

    /// 控制层
    private let controlView = ZHHPlayerControlView()

    /// 横屏全屏
    private let landscapeButton = RotationTypeViewController.makeButton(title: "Landscape")

    /// 竖屏全屏
    private let portraitButton = RotationTypeViewController.makeButton(title: "Portrait")

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "旋转类型"
        view.backgroundColor = .white
        setupUI()
        setupConstraints()
        setupPlayer()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .default }
}

// MARK: - 搭建

private extension RotationTypeViewController {

    /// 添加子视图并绑定事件
    func setupUI() {
        view.addSubview(containerView)
        view.addSubview(landscapeButton)
        view.addSubview(portraitButton)
        landscapeButton.addTarget(self, action: #selector(landscapeClick), for: .touchUpInside)
        portraitButton.addTarget(self, action: #selector(portraitClick), for: .touchUpInside)
    }

    /// 约束
    func setupConstraints() {
        containerView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(containerView.snp.width).multipliedBy(9.0 / 16.0)
        }
        landscapeButton.snp.makeConstraints { make in
            make.top.equalTo(containerView.snp.bottom).offset(30)
            make.centerX.equalToSuperview().offset(-70)
            make.size.equalTo(CGSize(width: 120, height: 40))
        }
        portraitButton.snp.makeConstraints { make in
            make.centerY.equalTo(landscapeButton)
            make.centerX.equalToSuperview().offset(70)
            make.size.equalTo(CGSize(width: 120, height: 40))
        }
    }

    /// 创建圆角按钮
    static func makeButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .systemBlue
        button.layer.cornerRadius = 8
        return button
    }

    /// 创建播放器并设置标题 / 地址
    func setupPlayer() {
        let manager = ZHHAVPlayerManager()
        player = ZHHPlayerController(playerManager: manager, containerView: containerView)
        player.controlView = controlView
        manager.assetURL = DemoMediaCatalog.iPhoneDuoURL
        controlView.showTitle("视频标题", coverURLString: DemoMediaCatalog.videoCover, fullScreenMode: .landscape)
    }

    /// 横屏全屏
    @objc func landscapeClick() {
        controlView.fullScreenMode = .landscape
        player.rotateToOrientation(.landscapeRight, animated: true)
    }

    /// 竖屏全屏
    @objc func portraitClick() {
        controlView.fullScreenMode = .portrait
        player.enterPortraitFullScreen(true, animated: true)
    }
}
