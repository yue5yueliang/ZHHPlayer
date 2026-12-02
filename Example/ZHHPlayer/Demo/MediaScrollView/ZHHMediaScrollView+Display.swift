//
//  ZHHMediaScrollView+Display.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

// MARK: - 显示与通知

extension ZHHMediaScrollView {

    /// 从数据源读取总数，并处理 loadMore / 清空边界
    func fetchTotalCount() -> Int {
        let count = dataSource?.numberOfRows(in: self) ?? 0

        // loadMore 后 total 变大且仍停在合法档位时，清掉 pending，避免误走延迟复位
        let offsetY = contentOffset.y
        if count > pager.totalCount && pager.loadMore.hasPending && ScrollMetrics.isOffsetAligned(offsetY, height: viewHeight) {
            pager.loadMore.clear()
        }

        // 清空数据处理
        if pager.totalCount <= 0 && isLoaded {
            if let cell = currentCell {
                notifyDidEndDisplaying(cell: cell, at: currentIndex)
            }
            resetState()
        }

        return count
    }

    /// 清空槽位、临时态与翻页状态
    func resetState() {
        // 三槽与待删 Cell 回池
        for cell in slotTray.allCells {
            saveToReusablePool(cell)
        }
        saveToReusablePool(willRemoveCell)

        slotTray.clear()
        updateCell = nil
        lastWillDisplayCell = nil
        lastEndDisplayCell = nil

        // 尺寸 / 偏移归零
        updateContentSize(.zero)
        updateContentOffset(.zero)

        // 公开焦点与引擎状态复位
        defaultIndex = 0
        isLoaded = false
        currentIndex = 0
        pager = PagerState()
        willRemoveCell = nil
        willRemoveIndex = 0
    }

    /// 按 currentIndex 选中焦点槽并触发 willDisplay / didEndScrolling
    func updateDisplayCell(isFirstLoad: Bool) {
        // 按总数与焦点选槽
        var cell: ZHHMediaScrollViewCell?
        if pager.totalCount == 1 {
            cell = topCell
        } else if pager.totalCount == 2 {
            cell = currentIndex == 0 ? topCell : centerCell
        } else {
            if currentIndex == 0 {
                cell = topCell
            } else if currentIndex == pager.totalCount - 1 {
                cell = bottomCell
            } else {
                cell = centerCell
            }
        }

        if isFirstLoad || willRemoveCell != nil {
            // 首刷或删页后：清 willRemove，走完整 willDisplay → 停稳
            saveToReusablePool(willRemoveCell)
            willRemoveCell = nil
            willRemoveIndex = 0

            if let c = cell {
                notifyWillDisplay(cell: c, at: currentIndex)
            }
            lastWillDisplayCell = nil

            if let c = cell {
                didEndScrolling(to: c)
            }
        } else {
            // 二次 reload：减速中或停在非边界档时跳过，避免误提交
            if isDecelerating { return }
            if contentOffset.y > 0 && contentOffset.y != viewHeight * 2 { return }
            if let c = cell {
                didEndScrolling(to: c)
            }
        }
    }

    /// 无动画跳到指定下标对应页（更新 offset 并 didEndScrolling）
    func updateDisplayCell(at idx: Int) {
        let h = viewHeight

        // 按下标解析目标槽与对应分页 offset
        var cell: ZHHMediaScrollViewCell?
        var offsetY: CGFloat = 0
        if pager.totalCount == 1 {
            cell = topCell
            offsetY = 0
        } else if pager.totalCount == 2 {
            cell = idx == 0 ? topCell : centerCell
            offsetY = idx == 0 ? 0 : h
        } else {
            if idx == 0 {
                cell = topCell
                offsetY = 0
            } else if idx == pager.totalCount - 1 {
                cell = bottomCell
                offsetY = h * 2
            } else {
                cell = centerCell
                offsetY = h
            }
        }

        if let c = cell {
            notifyWillDisplay(cell: c, at: idx)
        }
        lastWillDisplayCell = nil

        updateContentOffset(CGPoint(x: 0, y: offsetY))

        if let c = cell {
            didEndScrolling(to: c)
        }
    }

    /// 转发 willDisplay（同 Cell 去重）
    func notifyWillDisplay(cell: ZHHMediaScrollViewCell, at idx: Int) {
        guard idx >= 0 && idx < pager.totalCount else { return }
        guard lastWillDisplayCell !== cell else { return }
        lastWillDisplayCell = cell
        mediaDelegate?.scrollView(self, willDisplay: cell, forRowAt: idx)
    }

    /// 转发 didEndDisplaying（同 Cell 去重）
    func notifyDidEndDisplaying(cell: ZHHMediaScrollViewCell, at idx: Int) {
        guard idx >= 0 && idx < pager.totalCount else { return }
        guard lastEndDisplayCell !== cell else { return }
        lastEndDisplayCell = cell
        mediaDelegate?.scrollView(self, didEndDisplaying: cell, forRowAt: idx)
    }

    /// 转发 didEndScrollingTo（适合开播）
    func notifyDidEndScrolling(cell: ZHHMediaScrollViewCell, at idx: Int) {
        guard idx >= 0 && idx < pager.totalCount else { return }
        mediaDelegate?.scrollView(self, didEndScrollingTo: cell, forRowAt: idx)
    }

    /// 停稳后：`pendingIndex` → `currentIndex`，并回调代理
    func didEndScrolling(to cell: ZHHMediaScrollViewCell) {
        pager.pendingIndex = max(0, min(pager.pendingIndex, pager.totalCount - 1))

        // 快滑时 willDisplay 可能指到别的 Cell，用最终焦点补一次
        if let lwdc = lastWillDisplayCell, willRemoveCell == nil {
            if cell !== lwdc && currentIndex != pager.pendingIndex {
                notifyWillDisplay(cell: cell, at: pager.pendingIndex)
            }
        }
        lastWillDisplayCell = nil
        lastEndDisplayCell = nil

        // 焦点变化时通知旧页离开（短列表 / 跳页 / 首末项）
        if currentIndex != pager.pendingIndex && willRemoveCell == nil {
            if pager.totalCount <= 3 || pager.phase == .programmaticJump || currentIndex == 0 || currentIndex == pager.totalCount - 1 {
                if let cc = currentCell {
                    notifyDidEndDisplaying(cell: cc, at: currentIndex)
                }
                lastEndDisplayCell = nil
            }
        }

        // 提交对外焦点
        currentCell = cell
        currentIndex = pager.pendingIndex

        // 停稳提交点：校验「引擎下标已与对外焦点对齐」这一核心不变量
        // 放在 handleRemovePage 之前——删空时该方法会提前 return，放在之后会误报
        #if DEBUG
        assert(pager.pendingIndex == currentIndex, "静止时 pendingIndex 应等于 currentIndex")
        assert(currentIndex >= 0 && currentIndex < pager.totalCount, "currentIndex 越界：\(currentIndex)/\(pager.totalCount)")
        #endif

        // 若本轮是删页动画落地，先走移除重建
        if willRemoveCell != nil {
            handleRemovePage()
        }

        notifyDidEndScrolling(cell: cell, at: currentIndex)
    }

    /// 删页公共前置：回调业务删数据 → 重拉总数 → 夹紧焦点，返回结果总数（0 表示已清空）
    /// - 焦点夹紧规则：越过末项则回退一格；否则由调用方决定落点（无动画保持原位 / 动画落到 willRemoveIndex）
    @discardableResult
    func commitRemoveAndFetchCount(focusFallback: Int?) -> Int {
        if let cell = willRemoveCell {
            mediaDelegate?.scrollView(self, didRemove: cell, forRowAt: willRemoveIndex)
        }

        pager.totalCount = fetchTotalCount()
        guard pager.totalCount > 0 else { return 0 }

        if currentIndex >= pager.totalCount {
            currentIndex = pager.totalCount - 1
        } else if let fallback = focusFallback {
            currentIndex = fallback
        }
        pager.pendingIndex = currentIndex
        return pager.totalCount
    }

    /// 无动画移除当前页并 reload
    func doRemoveCurrentPage() {
        guard currentCell != nil else { return }

        // 无动画删页：焦点保持原位，越过末项时回退一格
        // 必须先回调再摘槽——willRemoveCell 是 weak，提前摘掉槽的强引用会让它变 nil
        guard commitRemoveAndFetchCount(focusFallback: nil) > 0 else { return }

        // 从槽引用上摘掉被删实例（避免 rebuild 仍指向旧对象）
        if topCell === willRemoveCell { topCell = nil }
        if centerCell === willRemoveCell { centerCell = nil }
        if bottomCell === willRemoveCell { bottomCell = nil }

        reloadData()
        updateContentOffsetIfNeeded()
    }

    /// 动画翻页结束后完成移除：回调、重建槽位
    func handleRemovePage() {
        guard commitRemoveAndFetchCount(focusFallback: willRemoveIndex) > 0 else { return }

        saveToReusablePool(willRemoveCell)
        willRemoveCell = nil
        willRemoveIndex = 0

        if let cc = currentCell {
            notifyWillDisplay(cell: cc, at: currentIndex)
        }

        // 回池所有非焦点 Cell，清空三槽；焦点槽由 SlotTray 按焦点行推导，再把 currentCell 挂回
        guard let focusSlot = SlotTray.focusSlot(forRowAt: currentIndex, totalCount: pager.totalCount) else { return }
        for cell in slotTray.clearExcept(focusCell: currentCell) {
            saveToReusablePool(cell)
        }
        slotTray[focusSlot] = currentCell
        switch focusSlot {
        case .top:
            createCenterCell(at: currentIndex + 1)
            if pager.totalCount >= 3 { createBottomCell(at: currentIndex + 2) }
            pager.pendingIndex = 0
        case .center:
            createTopCell(at: currentIndex - 1)
            createBottomCell(at: currentIndex + 1)
        case .bottom:
            createTopCell(at: currentIndex - 2)
            createCenterCell(at: currentIndex - 1)
        }

        triggerLayout()
        updateContentSizeIfNeeded()
        updateContentOffsetIfNeeded()
    }
}

// MARK: - 内容尺寸与偏移

extension ZHHMediaScrollView {

    /// 按总数（最多三槽）更新 contentSize
    func updateContentSizeIfNeeded() {
        let count = max(1, min(pager.totalCount, ScrollMetrics.slotCount))
        updateContentSize(CGSize(width: viewWidth, height: viewHeight * CGFloat(count)))
    }

    /// 按 currentIndex 落到合法翻页 offset（0 / h / 2h）
    func updateContentOffsetIfNeeded() {
        let h = viewHeight
        var offsetY: CGFloat = 0

        // 空 / 短列表 / 长列表首中末 三档
        if pager.totalCount == 0 {
            offsetY = 0
        } else if pager.totalCount <= 2 {
            offsetY = currentIndex == 0 ? 0 : h
        } else {
            if currentIndex == 0 {
                offsetY = 0
            } else if currentIndex == pager.totalCount - 1 {
                offsetY = h * 2
            } else {
                offsetY = h
            }
        }

        updateContentOffset(CGPoint(x: 0, y: offsetY))
    }

    /// 写入 contentSize，并标记同步中以免 didScroll 误处理
    func updateContentSize(_ size: CGSize) {
        guard contentSize != size else { return }
        pager.beginSyncingOffset()
        contentSize = size
    }

    /// 写入 contentOffset，并标记同步中以免 didScroll 误处理
    func updateContentOffset(_ offset: CGPoint) {
        guard contentOffset != offset else { return }
        pager.beginSyncingOffset()
        contentOffset = offset
    }

    /// 亚像素偏差吸附到最近合法翻页 offset
    func fixContentOffsetY(_ offsetY: inout CGFloat) {
        let h = viewHeight
        for target in ScrollMetrics.alignedOffsets(height: h) {
            let diff = abs(offsetY - target)
            if diff > 0 && diff < 1 {
                offsetY = target
                updateContentOffset(CGPoint(x: 0, y: target))
                break
            }
        }
    }
}
