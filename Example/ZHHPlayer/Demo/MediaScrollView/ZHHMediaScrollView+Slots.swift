//
//  ZHHMediaScrollView+Slots.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

// MARK: - 槽位更新类型

extension ZHHMediaScrollView {
    /// 按目标页位置决定要填充哪些槽
    enum CellUpdateType {
        /// 停在首项：更新上 / 中
        case top
        /// 停在中间：更新上 / 中 / 下
        case center
        /// 停在末项：更新中 / 下
        case bottom
    }
}

// MARK: - 槽位创建与轮转

extension ZHHMediaScrollView {

    /// 按 `pendingIndex` 与总数决定槽位类型并创建
    func createCellsIfNeeded() {
        let idx = pager.pendingIndex
        var type: CellUpdateType = .top

        // ≥3 时按首 / 中 / 末选填充策略
        if pager.totalCount >= 3 {
            if idx == 0 {
                type = .top
            } else if idx == pager.totalCount - 1 {
                type = .bottom
            } else {
                type = .center
                // 焦点还在底槽时先轮转回中档，再统一 create
                if currentCell != nil && currentCell === bottomCell {
                    if contentOffset.y > viewHeight * 2 { return }
                    updateContentOffsetIfNeeded()
                    updateUpScrollCell(at: idx)
                }
            }
        }

        createCell(type: type, index: idx)
    }

    /// 按类型填充对应槽位
    func createCell(type: CellUpdateType, index idx: Int) {
        switch type {
        case .top:
            // 首项：上=0，中=1；多余下槽回池
            createTopCell(at: 0)
            if pager.totalCount > 1 {
                createCenterCell(at: 1)
            }
            if bottomCell != nil && pager.pendingIndex == currentIndex {
                saveToReusablePool(bottomCell)
                bottomCell = nil
            }

        case .center:
            // 中项：按是否仍停在 2h 决定邻页下标
            if contentOffset.y > viewHeight * 2 {
                createTopCell(at: idx - 2)
                createCenterCell(at: idx - 1)
                createBottomCell(at: idx)
            } else {
                createTopCell(at: idx - 1)
                createCenterCell(at: idx)
                createBottomCell(at: idx + 1)
            }

        case .bottom:
            // 末项：只保留中/下，上槽回池
            if topCell != nil {
                saveToReusablePool(topCell)
                topCell = nil
            }
            createCenterCell(at: idx - 1)
            createBottomCell(at: idx)
        }

        triggerLayout()
    }

    /// 创建上槽并挂到视图
    func createTopCell(at idx: Int) {
        guard idx >= 0 && idx < pager.totalCount else { return }
        updateCell = topCell
        topCell = fetchCell(at: idx)
        if let cell = topCell { addSubview(cell) }
    }

    /// 创建中槽并挂到视图
    func createCenterCell(at idx: Int) {
        guard idx >= 0 && idx < pager.totalCount else { return }
        updateCell = centerCell
        centerCell = fetchCell(at: idx)
        if let cell = centerCell { addSubview(cell) }
    }

    /// 创建下槽并挂到视图
    func createBottomCell(at idx: Int) {
        guard idx >= 0 && idx < pager.totalCount else { return }
        updateCell = bottomCell
        bottomCell = fetchCell(at: idx)
        if let cell = bottomCell { addSubview(cell) }
    }

    /// 上槽为空时才创建
    func createTopCellIfNeeded(at idx: Int) {
        guard idx >= 0 && idx < pager.totalCount else { return }
        guard topCell == nil else { return }
        createTopCell(at: idx)
        triggerLayout()
    }

    /// 下槽为空时才创建
    func createBottomCellIfNeeded(at idx: Int) {
        guard idx >= 0 && idx < pager.totalCount else { return }
        guard bottomCell == nil else { return }
        createBottomCell(at: idx)
        triggerLayout()
    }

    /// 向数据源索取指定下标 Cell
    func fetchCell(at idx: Int) -> ZHHMediaScrollViewCell? {
        guard idx >= 0 && idx < pager.totalCount else { return nil }
        return dataSource?.scrollView(self, cellForRowAt: idx)
    }

    /// 上滑越页后轮转槽位（回收上槽，中→上、下→中，再拉新下槽）
    func updateUpScrollCell(at idx: Int) {
        // 仅中间段可轮转；首末几何不走此路径
        guard idx >= 1 && idx <= pager.totalCount - 2 else { return }
        saveToReusablePool(slotTray.rotateUp())
        bottomCell = fetchCell(at: idx + 1)
        if let cell = bottomCell { addSubview(cell) }
        triggerLayout()
    }

    /// 下滑越页后轮转槽位（回收下槽，中→下、上→中，再拉新上槽）
    func updateDownScrollCell(at idx: Int) {
        guard idx >= 1 && idx <= pager.totalCount - 2 else { return }
        saveToReusablePool(slotTray.rotateDown())
        topCell = fetchCell(at: idx - 1)
        if let cell = topCell { addSubview(cell) }
        triggerLayout()
    }
}
