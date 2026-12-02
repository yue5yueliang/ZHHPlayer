//
//  PlayerDemoViewModel.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit

/// Demo ViewModel：首页精选入口（基础播放 / 基础能力 / 列表策略 / 业务切片）
final class PlayerDemoViewModel {

    /// 首页分区
    private(set) var sections: [PlayerDemoSection] = []

    /// 列表媒资
    private(set) var listItems: [PlayerMediaItem] = DemoMediaCatalog.listItems

    /// 普通播放示例地址
    var normalURL: URL { DemoMediaCatalog.defaultURL }

    /// 分区数
    var numberOfSections: Int { sections.count }

    /// 指定分区条目数
    func numberOfItems(in section: Int) -> Int {
        guard sections.indices.contains(section) else { return 0 }
        return sections[section].items.count
    }

    /// 分区标题
    func sectionTitle(at section: Int) -> String? {
        guard sections.indices.contains(section) else { return nil }
        return sections[section].title
    }

    /// 条目
    func item(at indexPath: IndexPath) -> PlayerDemoItem? {
        guard sections.indices.contains(indexPath.section),
              sections[indexPath.section].items.indices.contains(indexPath.row) else { return nil }
        return sections[indexPath.section].items[indexPath.row]
    }

    /// 列表条目
    func listItem(at index: Int) -> PlayerMediaItem? {
        guard listItems.indices.contains(index) else { return nil }
        return listItems[index]
    }

    /// 列表播放地址
    var listAssetURLs: [URL] { listItems.map(\.url) }

    /// 根据场景创建目标页
    func makeViewController(for kind: PlayerDemoSceneKind) -> UIViewController {
        switch kind {
        case .playerDemo:
            return BasicPlayerDemoViewController()
        case .listAutoPlay:
            return ListAutoPlayDemoViewController()
        case .rotationLab:
            return RotationLabViewController()
        case .customControl:
            return CustomControlDemoViewController()
        case .adPlayer:
            return ADPlayerViewController()
        case .listStrategyLab:
            return ListStrategyLabViewController()
        case .tableMix:
            return TableMixViewController()
        case .tableHeader:
            return TableHeaderPlayerViewController()
        case .scrollViewPlayer:
            return ScrollViewPlayerViewController()
        case .shortVideo:
            return ShortVideoDemoViewController()
        case .tableWeChat:
            return TableWeChatViewController()
        case .horizontalCollection:
            return HorizontalCollectionViewController()
        }
    }

    /// 加载首页精选数据
    func loadData() {
        sections = [
            PlayerDemoSection(title: "基础播放", items: [
                PlayerDemoItem(title: "普通播放", subtitle: "连播 / 切源 / Push 列表、全屏、小窗与画中画", kind: .playerDemo),
                PlayerDemoItem(title: "列表自动播放", subtitle: "滚动停止自动播；消失后停播；记忆进度", kind: .listAutoPlay)
            ]),
            PlayerDemoSection(title: "基础能力", items: [
                PlayerDemoItem(title: "全屏与旋转", subtitle: "横竖全屏、键盘避让、Present 横屏页", kind: .rotationLab),
                PlayerDemoItem(title: "自定义控制层", subtitle: "自定义控制栏换皮（Session 绑定）", kind: .customControl),
                PlayerDemoItem(title: "广告切换", subtitle: "前贴广告 → 正片，控制层切换", kind: .adPlayer)
            ]),
            PlayerDemoSection(title: "列表策略", items: [
                PlayerDemoItem(title: "列表策略实验室", subtitle: "页内切换：自动播 / 点击播 / 小窗 / 明暗", kind: .listStrategyLab),
                PlayerDemoItem(title: "混合 Cell", subtitle: "视频行与非视频行混排，只命中带容器的行", kind: .tableMix),
                PlayerDemoItem(title: "Header 播放", subtitle: "表头固定容器，滚出转小窗，点行切源", kind: .tableHeader),
                PlayerDemoItem(title: "ScrollView 小窗", subtitle: "普通 ScrollView 内固定容器 + 小浮窗", kind: .scrollViewPlayer)
            ]),
            PlayerDemoSection(title: "业务切片", items: [
                PlayerDemoItem(title: "短视频", subtitle: "MediaScroll 竖滑；可从网格定位进入", kind: .shortVideo),
                PlayerDemoItem(title: "微信朋友圈", subtitle: "方图、竖屏全屏、禁横向拖动手势", kind: .tableWeChat),
                PlayerDemoItem(title: "横向卡片流", subtitle: "横向 Collection 自动播与翻页", kind: .horizontalCollection)
            ])
        ]
    }
}
