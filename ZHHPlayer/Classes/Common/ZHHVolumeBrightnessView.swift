//
//  ZHHVolumeBrightnessView.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  音量 / 亮度调节时的居中提示条（图标 + 进度）。
//
import UIKit
import MediaPlayer

// MARK: - 类型

/// 音量 / 亮度提示类型
public enum ZHHVolumeBrightnessType: Int {
    /// 音量
    case volume
    /// 亮度
    case brightness
}

// MARK: - ZHHVolumeBrightnessView

/// 音量 / 亮度调节提示条。
///
/// 职责：手势或系统音量变化时，在顶部显示图标 + 进度条，1.5 秒后自动淡出；
/// 同时负责在全屏时挂载隐藏的 `MPVolumeView`，屏蔽系统自带的音量 HUD。
/// 用法：`updateProgress(_:volumeBrightnessType:)` 刷新并显示；`removeSystemVolumeView()` / `addSystemVolumeView()` 控制系统音量 HUD。
public class ZHHVolumeBrightnessView: UIView {
    // MARK: - 属性

    /// 当前提示类型，设置时会同步刷新图标
    public private(set) var volumeBrightnessType: ZHHVolumeBrightnessType = .volume {
        didSet { updateTypeIcon() }
    }

    /// 进度条
    public private(set) lazy var progressView: UIProgressView = {
        let view = UIProgressView()
        view.progressTintColor = .white
        view.trackTintColor = UIColor.lightGray.withAlphaComponent(0.4)
        return view
    }()

    /// 图标
    public private(set) lazy var iconImageView = UIImageView()

    /// 用于屏蔽系统音量 HUD 的音量视图（放到屏幕外）
    private lazy var volumeView: MPVolumeView = {
        let view = MPVolumeView()
        view.frame = CGRect(x: -1000, y: -1000, width: 100, height: 100)
        return view
    }()

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(iconImageView)
        addSubview(progressView)
        hideTipView()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        addSubview(iconImageView)
        addSubview(progressView)
        hideTipView()
    }

    deinit {
        addSystemVolumeView()
    }

    // MARK: - 布局

    public override func layoutSubviews() {
        super.layoutSubviews()

        let viewWidth = frame.size.width
        let viewHeight = frame.size.height
        let margin: CGFloat = 10

        // 图标：左侧垂直居中
        let iconSize: CGFloat = 20
        iconImageView.frame = CGRect(x: margin, y: (viewHeight - iconSize) / 2, width: iconSize, height: iconSize)

        // 进度条：图标右侧，铺满剩余宽度
        let progressX = iconImageView.frame.maxX + margin
        let progressHeight: CGFloat = 2
        progressView.frame = CGRect(x: progressX, y: (viewHeight - progressHeight) / 2, width: viewWidth - progressX - margin, height: progressHeight)

        // 胶囊外形
        layer.cornerRadius = viewHeight / 2
        layer.masksToBounds = true
    }
}

// MARK: - 对外方法

public extension ZHHVolumeBrightnessView {
    /// 刷新进度与图标并显示提示条，1.5 秒后自动隐藏
    ///
    /// - Parameters:
    ///   - progress: 进度，自动限制在 0...1
    ///   - volumeBrightnessType: 音量或亮度
    func updateProgress(_ progress: CGFloat, volumeBrightnessType: ZHHVolumeBrightnessType) {
        let progress = min(max(progress, 0), 1)
        progressView.progress = Float(progress)
        self.volumeBrightnessType = volumeBrightnessType

        // 按类型与进度挑选图标
        var playerImage: UIImage?
        switch volumeBrightnessType {
        case .volume:
            if progress == 0 {
                playerImage = ZHHUtilities.imageNamed("ic_player_muted")
            } else if progress < 0.5 {
                playerImage = ZHHUtilities.imageNamed("ic_player_volume_low")
            } else {
                playerImage = ZHHUtilities.imageNamed("ic_player_volume_high")
            }
        case .brightness:
            if progress < 0.5 {
                playerImage = ZHHUtilities.imageNamed("ic_player_brightness_low")
            } else {
                playerImage = ZHHUtilities.imageNamed("ic_player_brightness_high")
            }
        }
        iconImageView.image = playerImage

        // 显示并重置自动隐藏计时
        isHidden = false
        alpha = 1
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideTipView), object: nil)
        perform(#selector(hideTipView), with: nil, afterDelay: 1.5)
    }

    /// 添加系统音量 view：实际是把屏幕外的 `MPVolumeView` 移除，恢复系统音量 HUD
    func addSystemVolumeView() {
        volumeView.removeFromSuperview()
    }

    /// 移除系统音量 view：实际是把屏幕外的 `MPVolumeView` 挂到 keyWindow，屏蔽系统音量 HUD
    func removeSystemVolumeView() {
        ZHHUtilities.keyWindow?.addSubview(volumeView)
    }
}

// MARK: - 私有辅助

private extension ZHHVolumeBrightnessView {
    /// 淡出并隐藏提示条
    @objc func hideTipView() {
        UIView.animate(withDuration: 0.5, animations: {
            self.alpha = 0
        }, completion: { _ in
            self.isHidden = true
        })
    }

    /// 按提示类型刷新默认图标（随后 `updateProgress` 会按进度覆盖）
    func updateTypeIcon() {
        switch volumeBrightnessType {
        case .volume: iconImageView.image = ZHHUtilities.imageNamed("ic_player_volume_high")
        case .brightness: iconImageView.image = ZHHUtilities.imageNamed("ic_player_brightness_high")
        }
    }
}
