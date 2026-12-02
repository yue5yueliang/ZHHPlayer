//
//  DemoScrollForwarding.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// UITableViewController / UICollectionView 列表 Demo 的滚动转发
enum DemoScrollForwarding {

    /// 转发给 ZHHPlayer 列表自动播放
    static func forwardScrollEvents(_ scrollView: UIScrollView) {
        scrollView.zhh_scrollViewDidScroll()
    }

    /// 减速结束
    static func forwardEndDecelerating(_ scrollView: UIScrollView) {
        scrollView.zhh_scrollViewDidEndDecelerating()
    }

    /// 拖拽结束
    static func forwardEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        scrollView.zhh_scrollViewDidEndDraggingWillDecelerate(decelerate)
    }

    /// 开始拖拽
    static func forwardBeginDragging(_ scrollView: UIScrollView) {
        scrollView.zhh_scrollViewWillBeginDragging()
    }

    /// 回到顶部
    static func forwardScrollToTop(_ scrollView: UIScrollView) {
        scrollView.zhh_scrollViewDidScrollToTop()
    }
}
