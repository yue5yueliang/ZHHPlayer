//
//  DemoCommon.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  Demo 公共工具：布局尺寸、后续可继续往这里加共用方法
//

import UIKit

/// Example Demo 公共能力入口（布局尺寸、共用方法等）。
enum DemoCommon {

    // MARK: - 短视频布局

    /// 系统 TabBar 内容区高度（不含底部安全区）
    static let tabBarContentHeight: CGFloat = 49

    /// 模拟宿主 TabBar 总高度 = 内容区 49 + 底部安全区（Home Indicator）
    static func tabBarHeight(safeAreaBottom: CGFloat) -> CGFloat {
        tabBarContentHeight + max(safeAreaBottom, 0)
    }
}
