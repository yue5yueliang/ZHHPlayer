//
//  DemoMediaCatalog.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit

/// Demo 媒资目录：优先加载 Bundle 内的 ZFPlayer `data.json`，缺失或解析失败时回退到内置列表。
///
/// 用法：列表类 Demo 统一从 `items` / `makeLayouts()` 取数；普通播放页使用 `normalAssetURLs`。
enum DemoMediaCatalog {

    /// ZF 示例统一使用的封面图
    static let videoCover = "https://upload-images.jianshu.io/upload_images/635942-14593722fe3f0695.png?imageMogr2/auto-orient/strip%7CimageView2/2/w/1240"

    /// 全屏 / 旋转 / 键盘 / 普通播放 Demo 默认片源（iPhone Duo）
    static let iPhoneDuoURL = URL(string: "https://vod.300hu.com/vod/24/541486b3291adb73751785c4c5c6157f/1166_4722457370_3_06a3d85f2.mp4?source=1&h265=1147_4722457370_2_44db40829.mp4")!

    /// 自定义控制层 / ScrollView Demo 使用的 Mac 宣传片
    static let macBruceURL = URL(string: "https://www.apple.com/105/media/cn/mac/family/2018/46c4b917_abfd_45a3_9b51_4e3054191797/films/bruce/mac-bruce-tpl-cn-2018_1280x720h.mp4")!

    /// 普通播放页 Change video 使用的 AirPods HLS
    static let airPodsURL = URL(string: "https://www.apple.com.cn/105/media/cn/airpods-pro/2022/d2deeb8e-83eb-48ea-9721-f567cf0fffa8/films/under-the-spell/airpods-pro-under-the-spell-tpl-cn-2022_16x9.m3u8")!

    /// 广告 Demo 使用的前贴广告
    static let adURL = URL(string: "https://fcvideo.cdn.bcebos.com/smart/f103c4fc97d2b2e63b15d2d5999d6477.mp4")!

    /// 默认单条地址
    static var defaultURL: URL { iPhoneDuoURL }

    /// 普通播放页的顺序地址表（对齐 ZFNormalViewController.assetURLs）
    static let normalAssetURLs: [URL] = [
        "https://vod.300hu.com/vod/24/541486b3291adb73751785c4c5c6157f/1166_4722457370_3_06a3d85f2.mp4?source=1&h265=1147_4722457370_2_44db40829.mp4",
        "https://www.apple.com/105/media/cn/mac/family/2018/46c4b917_abfd_45a3_9b51_4e3054191797/films/bruce/mac-bruce-tpl-cn-2018_1280x720h.mp4",
        "https://www.apple.com/105/media/us/mac/family/2018/46c4b917_abfd_45a3_9b51_4e3054191797/films/peter/mac-peter-tpl-cc-us-2018_1280x720h.mp4",
        "https://www.apple.com/105/media/us/mac/family/2018/46c4b917_abfd_45a3_9b51_4e3054191797/films/grimes/mac-grimes-tpl-cc-us-2018_1280x720h.mp4",
        "https://cdn.cnbj1.fds.api.mi-img.com/mi-mall/7194236f31b2e1e3da0fe06cfed4ba2b.mp4",
        "http://clips.vorwaerts-gmbh.de/big_buck_bunny.mp4",
        "http://vjs.zencdn.net/v/oceans.mp4",
        "https://media.w3.org/2010/05/sintel/trailer.mp4",
        "http://mirror.aarnet.edu.au/pub/TED-talks/911Mothers_2010W-480p.mp4"
    ].compactMap { URL(string: $0) }

    /// 兼容旧调用：普通播放页地址表
    static var assetURLs: [URL] { normalAssetURLs }

    /// 全部条目：启动后首次访问时从 Bundle 加载一次
    static let items: [PlayerMediaItem] = loadItems()

    /// 兼容旧调用：等同 `items`
    static var listItems: [PlayerMediaItem] { items }

    /// 从 Bundle 读取 `data.json`，失败则返回兜底数据
    ///
    /// - Parameter bundle: 资源所在 Bundle
    static func loadItems(from bundle: Bundle = .main) -> [PlayerMediaItem] {
        guard let path = bundle.path(forResource: "data", ofType: "json"),
              let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let root = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? [String: Any],
              let list = root["list"] as? [[String: Any]] else {
            return fallbackItems
        }

        let parsed = list.map(PlayerMediaItem.init(dictionary:)).filter { !$0.videoURL.isEmpty }
        return parsed.isEmpty ? fallbackItems : parsed
    }

    /// 标准 cell 布局（ZFTableViewCellLayout initWithData）
    static func makeLayouts() -> [DemoTableCellLayout] {
        items.map { DemoTableCellLayout(data: $0) }
    }

    /// 微信朋友圈布局（ZFTableViewCellLayout initWXData，视频区固定 200x200）
    static func makeWeChatLayouts() -> [DemoTableCellLayout] {
        items.map { DemoTableCellLayout(weChatData: $0) }
    }

    /// data.json 缺失时的兜底列表：覆盖横屏 / 竖屏两类视频，保证布局与全屏模式仍有差异
    static let fallbackItems: [PlayerMediaItem] = [
        PlayerMediaItem(title: "Sintel Trailer", videoURL: "https://media.w3.org/2010/05/sintel/trailer.mp4"),
        PlayerMediaItem(title: "Big Buck Bunny", videoURL: "https://www.w3schools.com/html/mov_bbb.mp4"),
        PlayerMediaItem(title: "iPhone Duo", videoURL: iPhoneDuoURL.absoluteString, videoWidth: 1920, videoHeight: 1080),
        PlayerMediaItem(title: "Mac Bruce", videoURL: macBruceURL.absoluteString, videoWidth: 1280, videoHeight: 720),
        PlayerMediaItem(title: "竖屏示例（Mac Peter）", videoURL: "https://www.apple.com/105/media/us/mac/family/2018/46c4b917_abfd_45a3_9b51_4e3054191797/films/peter/mac-peter-tpl-cc-us-2018_1280x720h.mp4", videoWidth: 540, videoHeight: 960),
        PlayerMediaItem(title: "Apple HLS", videoURL: "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/bipbop_4x3_variant.m3u8", videoWidth: 640, videoHeight: 480)
    ]
}
