//
//  ZHHMediaScrollView+Scroll.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

// MARK: - 滚动处理

extension ZHHMediaScrollView {

    /// 边界越页后延迟钉回中间页，避免与手势减速连触发冲突
    /// - Parameter idx: 非空时复位到该数据行并轮转；空则仅对当前焦点做停稳回调
    func delayUpdateCell(at idx: Int?) {
        guard pager.phase != .edgeSettleDelay else { return }
        pager.phase = .edgeSettleDelay

        DispatchQueue.main.asyncAfter(deadline: .now() + ScrollMetrics.edgeSettleDelay) { [weak self] in
            guard let self = self else { return }
            self.pager.phase = .idle
            self.pager.loadMore.clear()

            if let idx = idx {
                // 指定数据行：复位到中间页并轮转槽位
                self.pager.pendingIndex = idx
                self.updateContentOffset(CGPoint(x: 0, y: self.viewHeight))
                self.updateUpScrollCell(at: idx)
                if let cell = self.centerCell {
                    self.didEndScrolling(to: cell)
                }
            } else if let cell = self.currentCell {
                self.didEndScrolling(to: cell)
            }
        }
    }

    /// 拖动中按方向提前 willDisplay，并按需补邻槽
    func handleWillDisplayCell() {
        guard isDragging else { return }
        guard willRemoveCell == nil else { return }

        let offsetY = contentOffset.y
        let h = viewHeight

        if offsetY < lastOffsetY {
            // 下拉：预告上一行
            if offsetY < 0 { return }
            if offsetY > h * 2 { return }

            let idx = currentIndex - 1
            if currentCell === centerCell && offsetY > 0 && offsetY < h {
                if let cell = topCell { notifyWillDisplay(cell: cell, at: idx) }
            } else if currentCell === bottomCell && offsetY > h {
                if let cell = centerCell { notifyWillDisplay(cell: cell, at: idx) }
                createTopCellIfNeeded(at: idx - 1)
            }
        } else if offsetY > lastOffsetY {
            // 上拉：预告下一行
            if offsetY > h * 2 { return }

            let idx = currentIndex + 1
            if currentCell === topCell && offsetY > 0 && offsetY < h {
                if let cell = centerCell { notifyWillDisplay(cell: cell, at: idx) }
                createBottomCellIfNeeded(at: idx + 1)
            } else if currentCell === centerCell && offsetY > h {
                if let cell = bottomCell { notifyWillDisplay(cell: cell, at: idx) }
            }
        }
    }

    /// 长列表上滑越过底槽（offset >= 2h）：推进 pendingIndex 并轮转，或延迟复位。
    ///
    /// 状态入口（数据行语义）：
    /// - `pendingIndex == 0`：视觉已到第 3 槽 → 落到数据行 2 后轮转
    /// - 否则引擎 +1；末项记 loadMore pending
    /// - 中间段钉回 y=h 并 `updateUpScrollCell(at: pendingIndex)`
    func handleUpScroll(offsetY: CGFloat, viewH: CGFloat) {
        // 离开旧焦点页时补 didEndDisplaying（动画翻页结束也清 phase）
        if currentCell !== bottomCell && (isDragging || isDecelerating || pager.phase == .animatedPageTurn) {
            if pager.phase == .animatedPageTurn { pager.phase = .idle }
            if let cell = currentCell {
                notifyDidEndDisplaying(cell: cell, at: currentIndex)
            }
        }

        // 引擎仍在首项档：越过底槽等价于落到数据行 2（三槽 [0,1,2] 已铺满）
        if pager.pendingIndex == 0 {
            if pager.loadMore.hasPending {
                delayUpdateCell(at: 2)
            } else {
                pager.pendingIndex = 2
                updateContentOffset(CGPoint(x: 0, y: viewH))
                updateUpScrollCell(at: 2)
            }
            return
        }

        // 推进引擎；已在末项则无法再上滑
        let engine = pager.pendingIndex
        guard engine < pager.totalCount - 1 else { return }
        let next = engine + 1
        pager.pendingIndex = next

        // 刚滑到末项：记 pending，等 loadMore 或延迟复位
        if next == pager.totalCount - 1 {
            if pager.loadMore.hasGrown(currentCount: pager.totalCount) {
                delayUpdateCell(at: pager.loadMore.alignmentIndex)
            } else {
                pager.loadMore.record(pager.totalCount)
            }
            return
        }

        // 中间段：有 loadMore pending 则延迟对齐；否则钉回中间页并轮转
        if pager.loadMore.hasGrown(currentCount: pager.totalCount) {
            delayUpdateCell(at: next == 2 ? 2 : pager.loadMore.alignmentIndex)
        } else {
            guard pager.phase != .edgeSettleDelay else { return }
            updateContentOffset(CGPoint(x: 0, y: viewH))
            updateUpScrollCell(at: next)
        }
    }

    /// 长列表下滑越过顶槽（offset <= 0）：回退 pendingIndex 并轮转。
    ///
    /// 状态入口：
    /// - 清 `loadMore` pending
    /// - 末项回退两步（底槽布局），其余回退一步
    /// - `pendingIndex == 1 → 0` 时不钉中间页（回到首项几何）
    func handleDownScroll(offsetY: CGFloat, viewH: CGFloat) {
        // 离开旧焦点页时补 didEndDisplaying
        if currentCell !== topCell && (isDragging || isDecelerating || pager.phase == .animatedPageTurn) {
            if pager.phase == .animatedPageTurn { pager.phase = .idle }
            if let cell = currentCell {
                notifyDidEndDisplaying(cell: cell, at: currentIndex)
            }
        }

        // 下滑离开末项区域，清掉 loadMore 回弹标记
        pager.loadMore.clear()
        let engine = pager.pendingIndex

        if engine == 1 {
            // 回到首项几何：不钉中间页，仅回退引擎（轮转在 guard 内可能 no-op）
            pager.pendingIndex = 0
            updateDownScrollCell(at: 0)
        } else {
            // 末项底槽布局回退两步；其余回退一步后钉回 y=h 并轮转
            if engine == pager.totalCount - 1 {
                pager.pendingIndex = engine - 2
            } else {
                pager.pendingIndex = engine - 1
            }
            updateContentOffset(CGPoint(x: 0, y: viewH))
            updateDownScrollCell(at: pager.pendingIndex)
        }
    }
}

// MARK: - UIScrollViewDelegate（内部实现，对外经 mediaDelegate 转发）

extension ZHHMediaScrollView: UIScrollViewDelegate {

    /// 滚动中：短列表维护 loadMore pending；长列表在 0 / 2h 边界进 handleUp/Down。
    ///
    /// 状态入口：
    /// - `programmaticJump` / `syncingOffset` 直接忽略
    /// - 首项：`pendingIndex = 0`；末项：锚定 `loadMore`
    /// - 越界：只改 `pendingIndex`（见 handleUp/Down），停稳再写 `currentIndex`
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // 程序化无动画跳页期间忽略手势滚动
        guard pager.phase != .programmaticJump else { return }

        // 自身改 offset/contentSize 触发的回调只消费一次同步标记
        if pager.phase == .syncingOffset {
            pager.endSyncingOffset()
            return
        }

        let offsetY = scrollView.contentOffset.y
        let h = viewHeight
        let h2 = h * 2

        // 短列表（≤3）：不做三槽轮转，只维护 loadMore 回弹 pending
        if pager.totalCount <= ScrollMetrics.slotCount {
            if pager.loadMore.hasGrown(currentCount: pager.totalCount) {
                delayUpdateCell(at: nil)
            } else {
                pager.loadMore.record(pager.totalCount)
            }
            mediaDelegate?.scrollViewDidScroll?(scrollView)
            return
        }

        // 长列表 · 仍停在首项几何（引擎 0 且未越过中槽）
        if pager.pendingIndex == 0 && offsetY <= h {
            pager.pendingIndex = 0
            return
        }

        // 长列表 · 已在末项：记下 total，供追加数据后对比是否需要延迟复位
        if pager.pendingIndex > 0 && pager.pendingIndex == pager.totalCount - 1 && offsetY > h {
            pager.loadMore.recordIfEmpty(pager.totalCount)
            return
        }

        // 长列表 · 越过假 contentSize 边界：推进/回退 pendingIndex 并轮转槽
        if offsetY >= h2 {
            handleUpScroll(offsetY: offsetY, viewH: h)
        } else if offsetY <= 0 {
            handleDownScroll(offsetY: offsetY, viewH: h)
        } else if pager.loadMore.hasGrown(currentCount: pager.totalCount) {
            // 中间档但数据刚变长：延迟对齐，避免与手势抢状态
            delayUpdateCell(at: nil)
        }

        // 拖动中预告邻页；再把系统滚动事件转给业务
        handleWillDisplayCell()
        mediaDelegate?.scrollViewDidScroll?(scrollView)
    }

    /// 开始拖动：记录方向基准 offset，并转发
    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        lastOffsetY = scrollView.contentOffset.y
        mediaDelegate?.scrollViewWillBeginDragging?(scrollView)
    }

    /// 结束拖动：转发 mediaDelegate
    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        mediaDelegate?.scrollViewDidEndDragging?(scrollView, willDecelerate: decelerate)
    }

    /// 开始减速：转发 mediaDelegate
    public func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {
        mediaDelegate?.scrollViewWillBeginDecelerating?(scrollView)
    }

    /// 减速结束：与动画结束共用停稳逻辑
    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        mediaDelegate?.scrollViewDidEndDecelerating?(scrollView)
        scrollViewDidEndScrollingAnimation(scrollView)
    }

    /// 滚动动画 / 减速停稳：吸附档位、提交 pendingIndex → currentIndex、补邻槽
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        mediaDelegate?.scrollViewDidEndScrollingAnimation?(scrollView)

        guard pager.totalCount > 0 else { return }

        // 记下是否仍在边界延迟中；非延迟则回到 idle，供后续选槽判断
        let wasEdgeSettleDelay = pager.phase == .edgeSettleDelay
        if pager.phase != .edgeSettleDelay {
            pager.phase = .idle
        }

        var offsetY = scrollView.contentOffset.y
        let h = viewHeight

        // 首项上回弹未过半页：动画钉回 0，本轮不提交焦点
        if offsetY > 0 && offsetY < h && currentCell != nil && currentCell === topCell && currentIndex == 0 {
            setContentOffset(.zero, animated: true)
            return
        }

        // 亚像素偏差吸到 0 / h / 2h
        fixContentOffsetY(&offsetY)

        // 短列表：用 offset 反推 pendingIndex（无轮转引擎）
        if pager.totalCount <= ScrollMetrics.slotCount {
            pager.pendingIndex = Int((offsetY / h) + 0.5)
        }

        // 按停稳档位选焦点槽，并必要时修正长列表引擎下标
        var cell: ZHHMediaScrollViewCell?
        if offsetY <= 0 {
            cell = topCell
        } else if offsetY >= h && offsetY < h * 2 {
            if pager.totalCount > ScrollMetrics.slotCount {
                // 首项几何滚到中槽：0 → 1；末项几何回中槽：末项 → 末项-1
                if pager.pendingIndex == 0 {
                    pager.pendingIndex = 1
                } else if pager.pendingIndex == pager.totalCount - 1 {
                    pager.pendingIndex = pager.totalCount - 2
                }
            }
            cell = centerCell
            // 中档稳态必须钉在 y=h，保证下一次越界轮转基准正确
            if offsetY != h {
                updateContentOffset(CGPoint(x: 0, y: h))
            }
        } else if offsetY >= h * 2 {
            // 延迟复位进行中不切 bottom，避免与 delayUpdateCell 抢状态
            if !wasEdgeSettleDelay {
                cell = bottomCell
            }
        }

        guard let c = cell else { return }

        // pendingIndex → currentIndex，并回调 didEndScrollingTo（开播点）
        didEndScrolling(to: c)

        // 停在中槽时补齐上下邻页，保证继续滑时槽已就绪
        if pager.totalCount >= ScrollMetrics.slotCount && offsetY == h {
            createTopCellIfNeeded(at: currentIndex - 1)
            createBottomCellIfNeeded(at: currentIndex + 1)
        }
    }

    /// 缩放变化：转发 mediaDelegate
    public func scrollViewDidZoom(_ scrollView: UIScrollView) {
        mediaDelegate?.scrollViewDidZoom?(scrollView)
    }

    /// 将结束拖动（含目标 offset）：转发 mediaDelegate
    public func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        mediaDelegate?.scrollViewWillEndDragging?(scrollView, withVelocity: velocity, targetContentOffset: targetContentOffset)
    }

    /// 缩放视图：转发给 mediaDelegate
    public func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return mediaDelegate?.viewForZooming?(in: scrollView)
    }

    /// 开始缩放：转发 mediaDelegate
    public func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        mediaDelegate?.scrollViewWillBeginZooming?(scrollView, with: view)
    }

    /// 结束缩放：转发 mediaDelegate
    public func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        mediaDelegate?.scrollViewDidEndZooming?(scrollView, with: view, atScale: scale)
    }

    /// 是否允许点状态栏回顶：默认否，可由 mediaDelegate 覆盖
    public func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
        return mediaDelegate?.scrollViewShouldScrollToTop?(scrollView) ?? false
    }

    /// 已回顶：转发 mediaDelegate
    public func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {
        mediaDelegate?.scrollViewDidScrollToTop?(scrollView)
    }

    /// 调整后的 contentInset 变化：转发 mediaDelegate
    public func scrollViewDidChangeAdjustedContentInset(_ scrollView: UIScrollView) {
        mediaDelegate?.scrollViewDidChangeAdjustedContentInset?(scrollView)
    }
}
