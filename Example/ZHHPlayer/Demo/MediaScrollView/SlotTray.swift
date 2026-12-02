//
//  SlotTray.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

/// 三槽窗口：封装「上 / 中 / 下」三个复用槽位，以及「数据行 ↔ 槽位」的映射关系。
///
/// 这是三槽翻页方案的核心几何不变量——`cellForRow` / `indexForCell` 共用一份映射真源，
/// 避免两处手写 diff 补偿导致不一致。
///
/// 职责边界：
/// - 持有三槽引用、定位 Cell 所在槽、按焦点槽解析「某行在哪个槽 / 某槽是哪行」、执行槽位轮转。
/// - 不负责：Cell 的创建、复用池、视图树挂载（由 `ZHHMediaScrollView` 编排）。
struct SlotTray {

    /// 槽位（上 / 中 / 下，分别对应 offset 0 / h / 2h）
    enum Slot: Int, CaseIterable {
        case top = 0
        case center = 1
        case bottom = 2
    }

    // MARK: - 槽位引用

    var topCell: ZHHMediaScrollViewCell?
    var centerCell: ZHHMediaScrollViewCell?
    var bottomCell: ZHHMediaScrollViewCell?

    /// 按槽位读写 Cell
    subscript(_ slot: Slot) -> ZHHMediaScrollViewCell? {
        get {
            switch slot {
            case .top: return topCell
            case .center: return centerCell
            case .bottom: return bottomCell
            }
        }
        set {
            switch slot {
            case .top: topCell = newValue
            case .center: centerCell = newValue
            case .bottom: bottomCell = newValue
            }
        }
    }

    /// 当前挂载的全部非空 Cell（顺序固定：上 / 中 / 下）
    var allCells: [ZHHMediaScrollViewCell] {
        Slot.allCases.compactMap { self[$0] }
    }

    /// 定位某 Cell 当前所在的槽
    func slot(of cell: ZHHMediaScrollViewCell) -> Slot? {
        Slot.allCases.first { self[$0] === cell }
    }

    /// 清空三槽（仅解除引用，不回池）
    mutating func clear() {
        topCell = nil
        centerCell = nil
        bottomCell = nil
    }

    // MARK: - 数据行 ↔ 槽位映射（单一真源）

    /// 由焦点行 + 总数推导焦点槽（与 `ZHHMediaScrollView.updateDisplayCell` 的选槽规则一致）。
    /// 与 `slot(of:)`（按实际 Cell 定位）互为表里：正常状态下二者结果相同。
    static func focusSlot(forRowAt currentIndex: Int, totalCount: Int) -> Slot? {
        guard currentIndex >= 0 && currentIndex < totalCount else { return nil }
        if totalCount == 1 { return .top }
        if totalCount == 2 { return currentIndex == 0 ? .top : .center }
        if currentIndex == 0 { return .top }
        if currentIndex == totalCount - 1 { return .bottom }
        return .center
    }

    /// 槽位相对焦点行的偏移——这是唯一的映射真源：
    /// - 焦点在 top：top=0、center=+1（bottom 不存在）
    /// - 焦点在 center：top=-1、center=0、bottom=+1
    /// - 焦点在 bottom：center=-1、bottom=0（top 不存在）
    static func rowOffset(of slot: Slot, focusSlot: Slot) -> Int? {
        switch focusSlot {
        case .top:
            switch slot {
            case .top: return 0
            case .center: return 1
            case .bottom: return nil
            }
        case .center:
            switch slot {
            case .top: return -1
            case .center: return 0
            case .bottom: return 1
            }
        case .bottom:
            switch slot {
            case .top: return nil
            case .center: return -1
            case .bottom: return 0
            }
        }
    }

    /// 槽位 slot 当前对应的数据行；槽不存在 / 越界返回 nil
    func row(in slot: Slot, currentIndex: Int, totalCount: Int, focusSlot: Slot?) -> Int? {
        guard let focusSlot, let offset = Self.rowOffset(of: slot, focusSlot: focusSlot) else { return nil }
        let idx = currentIndex + offset
        guard idx >= 0 && idx < totalCount else { return nil }
        return idx
    }

    /// 数据行 index 当前落在哪个槽；不在可视窗口返回 nil
    func slot(forRowAt index: Int, currentIndex: Int, totalCount: Int, focusSlot: Slot?) -> Slot? {
        guard let focusSlot else { return nil }
        guard index >= 0 && index < totalCount else { return nil }
        let offset = index - currentIndex
        return Slot.allCases.first { Self.rowOffset(of: $0, focusSlot: focusSlot) == offset }
    }

    // MARK: - 轮转

    /// 上滑轮转：丢弃上槽（返回给调用方回池），中→上、下→中，下槽清空待填充
    @discardableResult
    mutating func rotateUp() -> ZHHMediaScrollViewCell? {
        let discarded = topCell
        topCell = centerCell
        centerCell = bottomCell
        bottomCell = nil
        return discarded
    }

    /// 下滑轮转：丢弃下槽（返回给调用方回池），中→下、上→中，上槽清空待填充
    @discardableResult
    mutating func rotateDown() -> ZHHMediaScrollViewCell? {
        let discarded = bottomCell
        bottomCell = centerCell
        centerCell = topCell
        topCell = nil
        return discarded
    }

    /// 以焦点 Cell 为准重建：回池所有非焦点 Cell 并返回给调用方，随后清空三槽
    /// （焦点 Cell 由调用方按推导槽挂回；按 Cell 而非按槽筛选，避免过渡态几何槽与实际焦点不一致）
    @discardableResult
    mutating func clearExcept(focusCell: ZHHMediaScrollViewCell?) -> [ZHHMediaScrollViewCell] {
        let discarded = allCells.filter { $0 !== focusCell }
        clear()
        return discarded
    }
}
