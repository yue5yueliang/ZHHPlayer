//
//  PlayerControlAppearance.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 12/02/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  控制层文案与外观配置；宿主可整体替换，避免写死中文/颜色。
//

import UIKit

/// 播放控制层文案与外观。
///
/// 职责：集中失败重试文案、主色与字体；不参与播控逻辑。
/// 用法：创建后赋给 `PlayerControlView.appearance`，或在 init 后立刻设置。
public struct PlayerControlAppearance {
    /// 加载失败按钮文案。
    public var failureRetryTitle: String
    /// 失败按钮标题色。
    public var failureRetryTitleColor: UIColor
    /// 失败按钮背景色。
    public var failureRetryBackgroundColor: UIColor
    /// 失败按钮字体。
    public var failureRetryFont: UIFont
    /// 进度条已播放色。
    public var progressMinimumTrackColor: UIColor
    /// 进度条未播放色。
    public var progressMaximumTrackColor: UIColor
    /// 进度条缓冲色。
    public var progressBufferTrackColor: UIColor

    /// 默认外观（白字深底）。
    public init(
        failureRetryTitle: String = "加载失败,点击重试",
        failureRetryTitleColor: UIColor = .white,
        failureRetryBackgroundColor: UIColor = UIColor(red: 0, green: 0, blue: 0, alpha: 0.7),
        failureRetryFont: UIFont = .systemFont(ofSize: 14),
        progressMinimumTrackColor: UIColor = .white,
        progressMaximumTrackColor: UIColor = UIColor.white.withAlphaComponent(0.2),
        progressBufferTrackColor: UIColor = UIColor.white.withAlphaComponent(0.35)
    ) {
        self.failureRetryTitle = failureRetryTitle
        self.failureRetryTitleColor = failureRetryTitleColor
        self.failureRetryBackgroundColor = failureRetryBackgroundColor
        self.failureRetryFont = failureRetryFont
        self.progressMinimumTrackColor = progressMinimumTrackColor
        self.progressMaximumTrackColor = progressMaximumTrackColor
        self.progressBufferTrackColor = progressBufferTrackColor
    }

    /// 库默认外观。
    public static let `default` = PlayerControlAppearance()
}
