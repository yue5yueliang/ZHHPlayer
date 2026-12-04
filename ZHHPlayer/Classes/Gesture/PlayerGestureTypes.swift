//
//  PlayerGestureTypes.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  手势领域类型定义。
//

import Foundation

/// 播放器手势类型。
public enum PlayerGestureType: UInt {
    /// 未知 / 未分类。
    case unknown
    /// 单击。
    case singleTap
    /// 双击。
    case doubleTap
    /// 单指滑动。
    case pan
    /// 双指捏合。
    case pinch
}

/// 滑动主方向。
public enum PlayerPanDirection: UInt {
    /// 尚未判定。
    case unknown
    /// 竖直滑动。
    case vertical
    /// 水平滑动。
    case horizontal
}

/// 触摸落点相对容器左右半区。
public enum PlayerPanLocation: UInt {
    /// 尚未判定。
    case unknown
    /// 左半区（通常映射亮度）。
    case left
    /// 右半区（通常映射音量）。
    case right
}

/// 滑动过程中的移动方向。
public enum PlayerPanMovingDirection: UInt {
    /// 尚未判定。
    case unknown
    /// 向上。
    case top
    /// 向左。
    case left
    /// 向下。
    case bottom
    /// 向右。
    case right
}

/// 需要禁用的手势类型。
public struct PlayerDisableGestureTypes: OptionSet {
    /// 原始位掩码。
    public let rawValue: UInt
    /// 用原始值创建。
    public init(rawValue: UInt) { self.rawValue = rawValue }

    /// 不禁用任何手势。
    public static let none = PlayerDisableGestureTypes([])
    /// 禁用单击。
    public static let singleTap = PlayerDisableGestureTypes(rawValue: 1 << 0)
    /// 禁用双击。
    public static let doubleTap = PlayerDisableGestureTypes(rawValue: 1 << 1)
    /// 禁用滑动。
    public static let pan = PlayerDisableGestureTypes(rawValue: 1 << 2)
    /// 禁用捏合。
    public static let pinch = PlayerDisableGestureTypes(rawValue: 1 << 3)
    /// 禁用长按。
    public static let longPress = PlayerDisableGestureTypes(rawValue: 1 << 4)
    /// 禁用全部手势。
    public static let all: PlayerDisableGestureTypes = [.singleTap, .doubleTap, .pan, .pinch, .longPress]
}

/// 需要禁用的滑动方向。
public struct PlayerDisablePanMovingDirection: OptionSet {
    /// 原始位掩码。
    public let rawValue: UInt
    /// 用原始值创建。
    public init(rawValue: UInt) { self.rawValue = rawValue }

    /// 不禁用任何方向。
    public static let none = PlayerDisablePanMovingDirection([])
    /// 禁用竖直滑动。
    public static let vertical = PlayerDisablePanMovingDirection(rawValue: 1 << 0)
    /// 禁用水平滑动。
    public static let horizontal = PlayerDisablePanMovingDirection(rawValue: 1 << 1)
    /// 禁用全部方向。
    public static let all: PlayerDisablePanMovingDirection = [.vertical, .horizontal]
}

/// 长按状态。
public enum PlayerLongPressState: UInt {
    /// 长按开始。
    case began
    /// 长按持续。
    case changed
    /// 长按结束 / 取消。
    case ended
}
