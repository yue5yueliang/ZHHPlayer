//
//  PlayerMediaItem.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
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

/// 列表 / 集合媒资，对应 `demo_feed.json` 精简字段。
struct PlayerMediaItem {
    /// 作者昵称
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
    /// 时长（秒）；未知为 0
    let duration: TimeInterval

    /// 手写条目（兜底数据与示例用）
    init(
        nickName: String = "Demo",
        headURL: String = "",
        title: String,
        videoURL: String,
        thumbnailURL: String = "",
        videoWidth: CGFloat = 1280,
        videoHeight: CGFloat = 720,
        thumbnailWidth: CGFloat = 1280,
        thumbnailHeight: CGFloat = 720,
        duration: TimeInterval = 0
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
        self.duration = duration
    }

    /// 从 `demo_feed.json` 单条字典解析。
    init(dictionary: [String: Any]) {
        nickName = Self.string(dictionary["author"], fallbackKeys: ["nick_name"], in: dictionary)
        headURL = Self.string(dictionary["avatar"], fallbackKeys: ["head"], in: dictionary)
        title = Self.string(dictionary["title"])
        videoURL = Self.string(dictionary["url"], fallbackKeys: ["video_url"], in: dictionary)
        thumbnailURL = Self.string(dictionary["cover"], fallbackKeys: ["thumbnail_url"], in: dictionary)

        let width = Self.number(dictionary["width"], fallbackKeys: ["video_width"], in: dictionary)
        let height = Self.number(dictionary["height"], fallbackKeys: ["video_height"], in: dictionary)
        videoWidth = width > 0 ? width : 1280
        videoHeight = height > 0 ? height : 720

        let coverWidth = Self.number(dictionary["cover_width"], fallbackKeys: ["thumbnail_width"], in: dictionary)
        let coverHeight = Self.number(dictionary["cover_height"], fallbackKeys: ["thumbnail_height"], in: dictionary)
        thumbnailWidth = coverWidth > 0 ? coverWidth : videoWidth
        thumbnailHeight = coverHeight > 0 ? coverHeight : videoHeight
        duration = TimeInterval(Self.number(dictionary["duration"]))
    }

    /// 播放地址；非法字符串时回退默认片源。
    var url: URL {
        if let url = URL(string: videoURL) { return url }
        if let escaped = videoURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed), let url = URL(string: escaped) {
            return url
        }
        return DemoMediaCatalog.defaultURL
    }

    /// 是否按竖屏比例布局（width < height）。
    var isVerticalVideo: Bool { videoWidth < videoHeight }

    /// 视频尺寸；缺失时回退 16:9。
    var videoSize: CGSize {
        guard videoWidth > 0, videoHeight > 0 else { return CGSize(width: 1280, height: 720) }
        return CGSize(width: videoWidth, height: videoHeight)
    }

    /// 按给定宽度计算列表中的视频高度。
    func videoHeight(forWidth width: CGFloat) -> CGFloat {
        let size = videoSize
        if isVerticalVideo { return width * 0.6 * size.height / size.width }
        return width * size.height / size.width
    }

    /// 解析字符串；可附带旧字段名兜底。
    private static func string(_ value: Any?, fallbackKeys: [String] = [], in dictionary: [String: Any]? = nil) -> String {
        if let text = value as? String, !text.isEmpty { return text }
        if let number = value as? NSNumber { return number.stringValue }
        if let dictionary {
            for key in fallbackKeys {
                let fallback = string(dictionary[key])
                if !fallback.isEmpty { return fallback }
            }
        }
        return ""
    }

    /// 解析数字；可附带旧字段名兜底。
    private static func number(_ value: Any?, fallbackKeys: [String] = [], in dictionary: [String: Any]? = nil) -> CGFloat {
        if let number = value as? NSNumber { return CGFloat(number.doubleValue) }
        if let text = value as? String, let double = Double(text) { return CGFloat(double) }
        if let dictionary {
            for key in fallbackKeys {
                let fallback = number(dictionary[key])
                if fallback > 0 { return fallback }
            }
        }
        return 0
    }
}
