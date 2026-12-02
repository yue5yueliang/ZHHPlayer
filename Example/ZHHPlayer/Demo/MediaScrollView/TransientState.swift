//
//  TransientState.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

/// 临时状态：滚动 / 回调过程中的短生命周期状态，按职责分组收敛。
///
/// 这些状态跨多个 extension 读写，且多为 weak 引用（不延长 Cell 生命周期）。
/// 主类用同名计算属性转发，外部访问方式不变。
struct TransientState {

    // MARK: - 复用上下文

    /// 当前正在更新的 Cell，dequeue 时优先复用
    weak var updateCell: ZHHMediaScrollViewCell?

    // MARK: - 代理回调去重

    /// 上次 willDisplay 的 Cell
    weak var lastWillDisplayCell: ZHHMediaScrollViewCell?
    /// 上次 didEndDisplaying 的 Cell
    weak var lastEndDisplayCell: ZHHMediaScrollViewCell?

    // MARK: - 待移除页

    /// 即将移除的 Cell
    weak var willRemoveCell: ZHHMediaScrollViewCell?
    /// 即将移除的数据下标
    var willRemoveIndex: Int = 0

    // MARK: - 拖动方向基准

    /// 上次记录的 contentOffset.y，用于判断上 / 下拉方向
    var lastOffsetY: CGFloat = 0

    /// 清空所有临时状态（resetState 用）
    mutating func reset() {
        updateCell = nil
        lastWillDisplayCell = nil
        lastEndDisplayCell = nil
        willRemoveCell = nil
        willRemoveIndex = 0
        lastOffsetY = 0
    }
}
