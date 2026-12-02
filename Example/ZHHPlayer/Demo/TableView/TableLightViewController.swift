//
//  TableLightViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// 列表明暗播放（当前）。
///
/// cell 保持黑底 + 黑色遮罩，只有当前播放行点亮；滚动过程中即可切换；
/// 消失比例 0.2；播完自动居中滚动并播放下一行，最后一行播完则停止。
final class TableLightViewController: BaseListPlayerViewController {

    // MARK: - 样式

    override var usesNormalCellStyle: Bool { false }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "列表明暗播放"
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        playShouldPlayCell()
        updateMasks(activeIndexPath: listPlayback.playingIndexPath, animated: false)
    }

    // MARK: - 列表播放配置

    override func configureListPlayback() {
        listPlayback.autoPlayOnScrollEnd = true
        listPlayback.playsWhileScrolling = true
        listPlayback.disappearPercent = 0.2
        listPlayback.outOfSightBehavior = .stop
    }

    /// 复用时按当前播放行还原遮罩，避免旧 alpha 残留。
    override func configureCell(_ cell: PlayerListCell, at indexPath: IndexPath) {
        let active = listPlayback.playingIndexPath
        cell.setMaskAlpha(active == indexPath || (active == nil && indexPath.row == 0) ? 0 : 1)
    }

    /// 播完：居中滚到下一行并播放；已是最后一行则停止。
    override func playerDidToEnd() {
        guard let current = listPlayback.playingIndexPath, current.row < layouts.count - 1 else {
            listPlayback.stop()
            return
        }

        let next = IndexPath(row: current.row + 1, section: 0)
        updateMasks(activeIndexPath: next, animated: true)
        tableView.scrollToRow(at: next, at: .middle, animated: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.play(at: next, scrollToTop: false)
        }
    }

    // MARK: - 滚动转发（叠加明暗）

    override func scrollViewDidScroll(_ scrollView: UIScrollView) {
        super.scrollViewDidScroll(scrollView)
        updateMasks(activeIndexPath: listPlayback.playingIndexPath, animated: true)
    }

    override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        super.scrollViewDidEndDecelerating(scrollView)
        updateMasks(activeIndexPath: listPlayback.playingIndexPath, animated: true)
    }

    override func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        super.scrollViewDidEndDragging(scrollView, willDecelerate: decelerate)
        if !decelerate {
            updateMasks(activeIndexPath: listPlayback.playingIndexPath, animated: true)
        }
    }

    override func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        super.scrollViewDidEndScrollingAnimation(scrollView)
        updateMasks(activeIndexPath: listPlayback.playingIndexPath, animated: true)
    }
}

// MARK: - 明暗遮罩

private extension TableLightViewController {

    /// 刷新可见 cell 的遮罩：当前行点亮，其余变暗。
    func updateMasks(activeIndexPath: IndexPath?, animated: Bool) {
        for case let cell as PlayerListCell in tableView.visibleCells {
            guard let indexPath = tableView.indexPath(for: cell) else { continue }
            let isActive = indexPath == activeIndexPath
            if animated {
                if isActive { cell.hideMaskView() } else { cell.showMaskView() }
            } else {
                cell.setMaskAlpha(isActive ? 0 : 1)
            }
        }
    }
}
