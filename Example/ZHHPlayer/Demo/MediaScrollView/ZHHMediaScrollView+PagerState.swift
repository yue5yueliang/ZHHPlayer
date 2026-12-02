//
//  ZHHMediaScrollView+PagerState.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

// MARK: - 翻页度量

extension ZHHMediaScrollView {
    /// 竖向翻页的度量常量（槽数、合法 offset、边界延迟），与槽位创建逻辑解耦
    enum ScrollMetrics {
        /// 同时存在的槽位数量
        static let slotCount = 3
        /// 边界延迟复位时长（秒）
        static let edgeSettleDelay: TimeInterval = 0.4

        /// 合法翻页 offset：0 / h / 2h
        static func alignedOffsets(height: CGFloat) -> [CGFloat] {
            [0, height, height * 2]
        }

        /// 当前 offset 是否恰好落在合法档位
        static func isOffsetAligned(_ offsetY: CGFloat, height: CGFloat) -> Bool {
            alignedOffsets(height: height).contains(offsetY)
        }
    }
}

// MARK: - 翻页阶段

extension ZHHMediaScrollView {
    /// 翻页交互阶段（互斥，替代多布尔交叉）
    enum PagerPhase: Equatable {
        /// 静止：`currentIndex` 已提交
        case idle
        /// 正在同步 contentOffset / contentSize，忽略 didScroll
        case syncingOffset
        /// 无动画程序化跳页
        case programmaticJump
        /// 有动画翻页（scrollToNext / Last）
        case animatedPageTurn
        /// 边界越页后延迟钉回中间页
        case edgeSettleDelay
    }
}

// MARK: - 翻页状态

extension ZHHMediaScrollView {
    /// 竖向翻页内部状态。
    ///
    /// 不变量：
    /// - 对外焦点只有 `currentIndex`（主类属性）
    /// - `pendingIndex` 是唯一内部引擎下标（动画目标 / 长列表轮转游标）；停稳后写回 `currentIndex`
    /// - 静止时 `pendingIndex == currentIndex`
    struct PagerState {
        /// 进行中的目标 / 轮转引擎下标（合并原 slotCursor + settlingIndex）
        var pendingIndex: Int = 0
        /// 数据总行数
        var totalCount: Int = 0
        /// 末页 / 短列表回弹状态（loadMore 前后对比，封装为语义状态机）
        var loadMore = LoadMorePending()
        /// 当前交互阶段
        var phase: PagerPhase = .idle

        /// 是否正在延迟复位中间页
        var isEdgeSettleDelayed: Bool { phase == .edgeSettleDelay }
        /// 无动画程序化跳页中
        var isProgrammaticJump: Bool { phase == .programmaticJump }
        /// 有动画翻页中
        var isAnimatedPageTurn: Bool { phase == .animatedPageTurn }
        /// 正在同步 offset
        var isSyncingOffset: Bool { phase == .syncingOffset }

        /// 重置引擎下标与阶段
        mutating func reset() {
            pendingIndex = 0
            loadMore.clear()
            phase = .idle
        }

        /// 进入同步 offset 阶段
        mutating func beginSyncingOffset() {
            phase = .syncingOffset
        }

        /// 同步 offset 的 didScroll 已消费，回到静止
        mutating func endSyncingOffset() {
            if phase == .syncingOffset { phase = .idle }
        }
    }
}
