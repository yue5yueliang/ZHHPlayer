//
//  TableMixViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// 混合 cell 列表（当前）。
///
/// 行数为 `2 * count + 1`，只有 `row % 3 == 1` 的行是视频 cell（对应数据下标 `(row - 1) / 3`），
/// 其余是 250 高的 `DemoOtherCell`；滚动中与滚动结束都会自动找最合适的视频 cell。
final class TableMixViewController: BaseListPlayerViewController {

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "混合cell样式"
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        playShouldPlayCell()
    }

    // MARK: - 列表播放配置

    override func configureListPlayback() {
        listPlayback.playsWhileScrolling = true
        listPlayback.autoPlayOnScrollEnd = true
        listPlayback.disappearPercent = 0.8
        listPlayback.outOfSightBehavior = .stop
    }

    // MARK: - 行映射

    override func numberOfRows() -> Int { 2 * layouts.count + 1 }

    /// 每 3 行里只有中间那行是视频。
    override func layoutIndex(for indexPath: IndexPath) -> Int? {
        guard indexPath.row % 3 == 1 else { return nil }
        let index = (indexPath.row - 1) / 3
        return layouts.indices.contains(index) ? index : nil
    }

    override func makeCell(for tableView: UITableView, at indexPath: IndexPath) -> UITableViewCell {
        guard layoutIndex(for: indexPath) != nil else {
            let cell = tableView.dequeueReusableCell(withIdentifier: DemoOtherCell.reuseIdentifier, for: indexPath) as! DemoOtherCell
            cell.configure(title: "其他 cell（非视频）")
            return cell
        }
        return super.makeCell(for: tableView, at: indexPath)
    }

    override func height(forRowAt indexPath: IndexPath) -> CGFloat {
        layoutIndex(for: indexPath) == nil ? 250 : super.height(forRowAt: indexPath)
    }

    /// 仅视频行响应点击；详情页未迁，此处为空操作。
    override func didSelect(rowAt indexPath: IndexPath) {
        guard layoutIndex(for: indexPath) != nil else { return }
    }
}
