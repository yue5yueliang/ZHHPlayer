//
//  ListAutoPlayDemoViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  列表自动播放：界面与数据对齐 TableAutoPlayViewController（UITableView + PlayerListCell），
//  播放链路为（PlayerSession / ListPlaybackManager / PlayerControlView）。
//

import UIKit
import ZHHPlayer

/// 列表自动播放页。
///
/// 与旧 `TableAutoPlayViewController` 一致：滚动停止自动播最合适 cell、消失比例 0.4 停播、
/// 记忆进度、点封面可起播；详情页未迁，行点击为空操作。
final class ListAutoPlayDemoViewController: BaseListPlayerViewController {

    // MARK: - 初始化

    /// 开启进度记忆，与旧 Auto 页 `resumePlayRecord` 对齐。
    init() {
        super.init(configuration: PlayerConfiguration(resumePlayRecord: true))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "列表自动播放"
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        playShouldPlayCell()
    }

    // MARK: - 列表播放配置

    override func configureListPlayback() {
        listPlayback.autoPlayOnScrollEnd = true
        listPlayback.disappearPercent = 0.4
        listPlayback.outOfSightBehavior = .stop
    }

    /// 自动列表：点封面直接起播，不滚到顶部。
    override func handlePlayTapped(at indexPath: IndexPath) {
        play(at: indexPath, scrollToTop: false)
    }

    /// 详情页未迁，行点击暂不处理。
    override func didSelect(rowAt indexPath: IndexPath) {}
}
