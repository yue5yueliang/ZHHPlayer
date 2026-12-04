//
//  DemoTableCellLayout.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit

/// 列表 cell 布局模型，移植自 ZFTableViewCellLayout。
///
/// 职责：在 cell 创建前一次性算好头像 / 昵称 / 视频区 / 播放按钮 / 标题 / 遮罩的 frame 与整行高度，
/// `PlayerListCell` 直接套用，`heightForRowAt` 直接读 `height`。
/// 用法：`DemoTableCellLayout(data:)` 为标准样式；`DemoTableCellLayout(weChatData:)` 为朋友圈 200x200 方形样式。
final class DemoTableCellLayout {

    /// 对应的媒资条目
    let data: PlayerMediaItem

    /// 头像
    private(set) var headerRect = CGRect.zero

    /// 昵称
    private(set) var nickNameRect = CGRect.zero

    /// 视频区（同时是播放器容器）
    private(set) var videoRect = CGRect.zero

    /// 中心播放按钮（相对视频区）
    private(set) var playButtonRect = CGRect.zero

    /// 标题
    private(set) var titleLabelRect = CGRect.zero

    /// 明暗遮罩
    private(set) var maskViewRect = CGRect.zero

    /// 整行高度
    private(set) var height: CGFloat = 0

    /// 是否竖屏视频
    var isVerticalVideo: Bool { data.isVerticalVideo }

    /// 标准视频高度
    var videoHeight: CGFloat { data.videoHeight(forWidth: Self.viewWidth) }

    /// 文本字体，与 cell 内 label 保持一致
    static let textFont = UIFont.systemFont(ofSize: 15)

    /// 参与计算的行宽（ZF 使用屏幕宽）
    private static var viewWidth: CGFloat { UIScreen.main.bounds.width }

    /// 标准样式：视频区撑满行宽，高度按视频比例（ZF initWithData）
    init(data: PlayerMediaItem) {
        self.data = data
        let margin: CGFloat = 10
        let viewWidth = Self.viewWidth

        // 头像与昵称
        updateHeaderAndNick(viewWidth: viewWidth, margin: margin)

        // 视频区：横向铺满，纵向按视频宽高比
        videoRect = CGRect(x: 0, y: headerRect.maxY + margin, width: viewWidth, height: videoHeight)

        // 播放按钮、标题、遮罩
        updateBottomRects(viewWidth: viewWidth, margin: margin, titleX: margin, titleWidth: viewWidth - 2 * margin)
    }

    /// 微信朋友圈样式：视频区固定 200x200 并左缩进 20（ZF initWXData）
    init(weChatData data: PlayerMediaItem) {
        self.data = data
        let margin: CGFloat = 10
        let viewWidth = Self.viewWidth

        // 头像与昵称
        updateHeaderAndNick(viewWidth: viewWidth, margin: margin)

        // 视频区：方形 200x200
        videoRect = CGRect(x: 20, y: headerRect.maxY + margin, width: 200, height: 200)

        // 播放按钮、标题、遮罩
        updateBottomRects(viewWidth: viewWidth, margin: margin, titleX: margin, titleWidth: viewWidth - 2 * margin)
    }

    /// 计算头像与昵称 frame
    private func updateHeaderAndNick(viewWidth: CGFloat, margin: CGFloat) {
        headerRect = CGRect(x: 10, y: 10, width: 30, height: 30)
        let nickX = headerRect.maxX + 10
        let nickWidth = Self.singleLineWidth(data.nickName, limitWidth: viewWidth - 2 * margin - nickX)
        nickNameRect = CGRect(x: nickX, y: 18, width: nickWidth, height: 15)
    }

    /// 计算播放按钮、标题、遮罩 frame 与整行高度（依赖 `videoRect`）
    private func updateBottomRects(viewWidth: CGFloat, margin: CGFloat, titleX: CGFloat, titleWidth: CGFloat) {
        let playSize: CGFloat = 44
        playButtonRect = CGRect(x: (videoRect.width - playSize) / 2, y: (videoRect.height - playSize) / 2, width: playSize, height: playSize)

        let titleHeight = Self.multiLineHeight(data.title, constrainedWidth: titleWidth)
        titleLabelRect = CGRect(x: titleX, y: videoRect.maxY + margin, width: titleWidth, height: titleHeight)

        height = titleLabelRect.maxY + margin
        maskViewRect = CGRect(x: 0, y: 0, width: viewWidth, height: height)
    }

    /// 单行文本宽度（受 limitWidth 限制，向上取整）
    private static func singleLineWidth(_ text: String, limitWidth: CGFloat) -> CGFloat {
        let rect = (text as NSString).boundingRect(
            with: CGSize(width: limitWidth, height: 15),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: textFont],
            context: nil
        )
        return min(ceil(rect.width), max(limitWidth, 0))
    }

    /// 多行文本高度（向上取整）
    private static func multiLineHeight(_ text: String, constrainedWidth: CGFloat) -> CGFloat {
        let rect = (text as NSString).boundingRect(
            with: CGSize(width: constrainedWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: textFont],
            context: nil
        )
        return ceil(rect.height)
    }
}
