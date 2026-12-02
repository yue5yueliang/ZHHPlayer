//
//  PlayerMediaItem.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// Demo 首页精选场景（按「验什么」分组）
enum PlayerDemoSceneKind {
    /// 单视频会话、手势、默认控制栏、全屏/浮窗协调器
    case playerDemo
    /// 列表自动播、滑出停播
    case listAutoPlay
    /// 全屏与旋转实验室（横竖全屏、键盘、Present 横屏）
    case rotationLab
    /// 自定义控制层
    case customControl
    /// 广告前后贴切换
    case adPlayer
    /// 列表策略实验室（自动 / 点击 / 小窗 / 明暗）
    case listStrategyLab
    /// 混合视频与非视频 Cell
    case tableMix
    /// Header 容器 + 小窗
    case tableHeader
    /// ScrollView 固定容器 + 小窗
    case scrollViewPlayer
    /// 短视频（Table / Collection 竖横 + 网格入口）
    case shortVideo
    /// 微信朋友圈竖屏全屏
    case tableWeChat
    /// 横向卡片流 Collection
    case horizontalCollection
}

/// 首页单个条目
struct PlayerDemoItem {
    /// 中文标题
    let title: String
    /// 说明：这一页主要测什么
    let subtitle: String
    /// 场景类型
    let kind: PlayerDemoSceneKind
}

/// 首页分区
struct PlayerDemoSection {
    /// 分区标题
    let title: String
    /// 条目
    let items: [PlayerDemoItem]
}

/// 列表 / 集合媒资，字段对齐 ZFTableData（data.json 中的 list 条目）
struct PlayerMediaItem {
    /// 昵称
    let nickName: String
    /// 头像地址
    let headURL: String
    /// 标题
    let title: String
    /// 视频地址
    let videoURL: String
    /// 封面地址
    let thumbnailURL: String
    /// 视频宽
    let videoWidth: CGFloat
    /// 视频高
    let videoHeight: CGFloat
    /// 封面宽
    let thumbnailWidth: CGFloat
    /// 封面高
    let thumbnailHeight: CGFloat

    /// 手写条目（兜底数据与示例用）
    init(
        nickName: String = "紫枫",
        headURL: String = "",
        title: String,
        videoURL: String,
        thumbnailURL: String = "",
        videoWidth: CGFloat = 640,
        videoHeight: CGFloat = 360,
        thumbnailWidth: CGFloat = 640,
        thumbnailHeight: CGFloat = 360
    ) {
        self.nickName = nickName
        self.headURL = headURL
        self.title = title
        self.videoURL = videoURL
        self.thumbnailURL = thumbnailURL
        self.videoWidth = videoWidth
        self.videoHeight = videoHeight
        self.thumbnailWidth = thumbnailWidth
        self.thumbnailHeight = thumbnailHeight
    }

    /// 从 data.json 的单条字典解析；字段可能是字符串也可能是数字，缺失按 0 / 空处理
    init(dictionary: [String: Any]) {
        nickName = Self.string(dictionary["nick_name"])
        headURL = Self.string(dictionary["head"])
        title = Self.string(dictionary["title"])
        videoURL = Self.string(dictionary["video_url"])
        thumbnailURL = Self.string(dictionary["thumbnail_url"])
        videoWidth = Self.number(dictionary["video_width"])
        videoHeight = Self.number(dictionary["video_height"])
        thumbnailWidth = Self.number(dictionary["thumbnail_width"])
        thumbnailHeight = Self.number(dictionary["thumbnail_height"])
    }

    /// 播放地址；字符串含非法字符时先做百分号转义，仍失败则回退为默认地址
    var url: URL {
        if let url = URL(string: videoURL) { return url }
        if let escaped = videoURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed), let url = URL(string: escaped) {
            return url
        }
        return DemoMediaCatalog.defaultURL
    }

    /// 是否竖屏视频（ZF：video_width < video_height）
    var isVerticalVideo: Bool { videoWidth < videoHeight }

    /// 视频尺寸；缺失时回退 16:9
    var videoSize: CGSize {
        guard videoWidth > 0, videoHeight > 0 else { return CGSize(width: 640, height: 360) }
        return CGSize(width: videoWidth, height: videoHeight)
    }

    /// 按给定宽度计算列表中的视频高度
    func videoHeight(forWidth width: CGFloat) -> CGFloat {
        let size = videoSize
        if isVerticalVideo { return width * 0.6 * size.height / size.width }
        return width * size.height / size.width
    }

    /// 解析字符串或数字为字符串
    private static func string(_ value: Any?) -> String {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    /// 解析字符串或数字为 CGFloat
    private static func number(_ value: Any?) -> CGFloat {
        if let number = value as? NSNumber { return CGFloat(number.doubleValue) }
        if let text = value as? String, let double = Double(text) { return CGFloat(double) }
        return 0
    }
}
