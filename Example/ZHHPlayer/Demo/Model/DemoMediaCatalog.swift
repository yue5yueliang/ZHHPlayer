//
//  DemoMediaCatalog.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit

/// Demo 媒资目录：优先加载 Bundle 内 `demo_feed.json`，失败时回退内置列表。
///
/// 片源优先选用国内可直连地址（Apple 中国站 / 百度 / 小米 / W3C 等），避免依赖需翻墙的 CDN。
/// 用法：列表类 Demo 统一从 `items` / `makeLayouts()` 取数；普通播放页使用 `normalAssetURLs`。
enum DemoMediaCatalog {

    /// 单页 Demo 默认封面
    static let videoCover = "https://picsum.photos/seed/zhh-mac-bruce/1280/720"

    /// 全屏 / 旋转 / 普通播放默认片源（Apple 中国站）
    static let iPhoneDuoURL = URL(string: "https://www.apple.com.cn/105/media/cn/mac/family/2018/46c4b917_abfd_45a3_9b51_4e3054191797/films/bruce/mac-bruce-tpl-cn-2018_1280x720h.mp4")!

    /// 自定义控制层 / ScrollView Demo 片源
    static let macBruceURL = iPhoneDuoURL

    /// 普通播放页切源使用的 HLS（Apple 流媒体 CDN）
    static let airPodsURL = URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8")!

    /// 广告 Demo 前贴
    static let adURL = URL(string: "https://fcvideo.cdn.bcebos.com/smart/f103c4fc97d2b2e63b15d2d5999d6477.mp4")!

    /// 默认单条地址
    static var defaultURL: URL { iPhoneDuoURL }

    /// 普通播放页顺序地址表（国内可直连优先）
    static let normalAssetURLs: [URL] = [
        "https://www.apple.com.cn/105/media/cn/mac/family/2018/46c4b917_abfd_45a3_9b51_4e3054191797/films/bruce/mac-bruce-tpl-cn-2018_1280x720h.mp4",
        "https://www.apple.com/105/media/us/mac/family/2018/46c4b917_abfd_45a3_9b51_4e3054191797/films/peter/mac-peter-tpl-cc-us-2018_1280x720h.mp4",
        "https://www.apple.com/105/media/us/mac/family/2018/46c4b917_abfd_45a3_9b51_4e3054191797/films/grimes/mac-grimes-tpl-cc-us-2018_1280x720h.mp4",
        "https://cdn.cnbj1.fds.api.mi-img.com/mi-mall/7194236f31b2e1e3da0fe06cfed4ba2b.mp4",
        "https://media.w3.org/2010/05/sintel/trailer.mp4",
        "https://vjs.zencdn.net/v/oceans.mp4",
        "https://www.w3schools.com/html/mov_bbb.mp4",
        "https://fcvideo.cdn.bcebos.com/smart/f103c4fc97d2b2e63b15d2d5999d6477.mp4"
    ].compactMap { URL(string: $0) }

    /// 兼容旧调用：普通播放页地址表
    static var assetURLs: [URL] { normalAssetURLs }

    /// 全部条目：启动后首次访问时从 Bundle 加载一次
    static let items: [PlayerMediaItem] = loadItems()

    /// 兼容旧调用：等同 `items`
    static var listItems: [PlayerMediaItem] { items }

    /// 从 Bundle 读取 `demo_feed.json`，失败则返回兜底数据。
    static func loadItems(from bundle: Bundle = .main) -> [PlayerMediaItem] {
        guard let path = bundle.path(forResource: "demo_feed", ofType: "json"),
              let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let root = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? [String: Any],
              let list = root["list"] as? [[String: Any]] else {
            return fallbackItems
        }

        let parsed = list.map(PlayerMediaItem.init(dictionary:)).filter { !$0.videoURL.isEmpty }
        return parsed.isEmpty ? fallbackItems : parsed
    }

    /// 标准 cell 布局
    static func makeLayouts() -> [DemoTableCellLayout] {
        items.map { DemoTableCellLayout(data: $0) }
    }

    /// 微信朋友圈布局（视频区固定 200x200）
    static func makeWeChatLayouts() -> [DemoTableCellLayout] {
        items.map { DemoTableCellLayout(weChatData: $0) }
    }

    /// `demo_feed.json` 缺失时的兜底列表
    static let fallbackItems: [PlayerMediaItem] = [
        PlayerMediaItem(
            nickName: "Apple",
            headURL: "https://i.pravatar.cc/150?u=zhh-mac-bruce",
            title: "Mac · Bruce",
            videoURL: iPhoneDuoURL.absoluteString,
            thumbnailURL: videoCover,
            duration: 30
        ),
        PlayerMediaItem(
            nickName: "Blender Foundation",
            headURL: "https://i.pravatar.cc/150?u=zhh-sintel",
            title: "Sintel Trailer",
            videoURL: "https://media.w3.org/2010/05/sintel/trailer.mp4",
            thumbnailURL: "https://picsum.photos/seed/zhh-sintel/1280/720",
            videoWidth: 1280,
            videoHeight: 544,
            duration: 52
        ),
        PlayerMediaItem(
            nickName: "Baidu CDN",
            headURL: "https://i.pravatar.cc/150?u=zhh-baidu",
            title: "Short Ad Clip",
            videoURL: adURL.absoluteString,
            thumbnailURL: "https://picsum.photos/seed/zhh-baidu/1280/720",
            duration: 15
        ),
        PlayerMediaItem(
            nickName: "ZHHPlayer Demo",
            headURL: "https://i.pravatar.cc/150?u=zhh-portrait",
            title: "Portrait Layout Demo",
            videoURL: iPhoneDuoURL.absoluteString,
            thumbnailURL: "https://picsum.photos/seed/zhh-portrait/720/1280",
            videoWidth: 720,
            videoHeight: 1280,
            thumbnailWidth: 720,
            thumbnailHeight: 1280,
            duration: 30
        )
    ]
}
