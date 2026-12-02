//
//  TableClickPlayViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// 点击播放列表（当前）。
///
/// 关闭滚动自动播；只有点封面才会起播，且该行先滚到顶部；
/// 整行滑出屏幕后停止；播完停止当前 cell。
final class TableClickPlayViewController: BaseListPlayerViewController {

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "点击播放"
    }

    // MARK: - 列表播放配置

    override func configureListPlayback() {
        listPlayback.autoPlayOnScrollEnd = false
        listPlayback.disappearPercent = 1
        listPlayback.outOfSightBehavior = .stop
    }

    /// 点击封面：滚到顶部后再起播。
    override func handlePlayTapped(at indexPath: IndexPath) {
        play(at: indexPath, scrollToTop: true)
    }
}
