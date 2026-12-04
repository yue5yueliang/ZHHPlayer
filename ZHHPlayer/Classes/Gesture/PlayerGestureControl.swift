//
//  PlayerGestureControl.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  纯手势识别层：只做识别与冲突处理，不解释成 seek / 音量 / 亮度。
//

import UIKit

/// 纯手势识别控制。
///
/// 职责：识别单击 / 双击 / 滑动 / 捏合 / 长按，并处理冲突与禁用；不解释业务意图。
/// 用法：`addGesture(to:)` 挂到容器；业务解释交给 `PlayerGestureManager`。
@MainActor
public final class PlayerGestureControl: NSObject {
    // MARK: - 回调

    /// 手势触发前的条件判断；返回 false 则忽略本次触摸。
    public var triggerCondition: ((PlayerGestureControl, PlayerGestureType, UIGestureRecognizer, UITouch) -> Bool)?
    /// 单击。
    public var singleTapped: ((PlayerGestureControl) -> Void)?
    /// 双击。
    public var doubleTapped: ((PlayerGestureControl) -> Void)?
    /// 滑动开始。
    public var beganPan: ((PlayerGestureControl, PlayerPanDirection, PlayerPanLocation) -> Void)?
    /// 滑动中；附带速度。
    public var changedPan: ((PlayerGestureControl, PlayerPanDirection, PlayerPanLocation, CGPoint) -> Void)?
    /// 滑动结束。
    public var endedPan: ((PlayerGestureControl, PlayerPanDirection, PlayerPanLocation) -> Void)?
    /// 捏合结束，回调缩放比。
    public var pinched: ((PlayerGestureControl, Float) -> Void)?
    /// 长按状态变化。
    public var longPressed: ((PlayerGestureControl, PlayerLongPressState) -> Void)?

    // MARK: - 手势识别器

    /// 单击识别器。
    public private(set) lazy var singleTap: UITapGestureRecognizer = {
        let gesture = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap))
        gesture.delegate = self
        gesture.delaysTouchesBegan = true
        gesture.delaysTouchesEnded = true
        gesture.numberOfTouchesRequired = 1
        gesture.numberOfTapsRequired = 1
        return gesture
    }()
    /// 双击识别器。
    public private(set) lazy var doubleTap: UITapGestureRecognizer = {
        let gesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        gesture.delegate = self
        gesture.delaysTouchesBegan = true
        gesture.delaysTouchesEnded = true
        gesture.numberOfTouchesRequired = 1
        gesture.numberOfTapsRequired = 2
        return gesture
    }()
    /// 单指滑动识别器。
    public private(set) lazy var panGR: UIPanGestureRecognizer = {
        let gesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        gesture.delegate = self
        gesture.delaysTouchesBegan = true
        gesture.delaysTouchesEnded = true
        gesture.maximumNumberOfTouches = 1
        gesture.cancelsTouchesInView = true
        return gesture
    }()
    /// 捏合识别器。
    public private(set) lazy var pinchGR: UIPinchGestureRecognizer = {
        let gesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        gesture.delegate = self
        gesture.delaysTouchesBegan = true
        return gesture
    }()
    /// 长按识别器。
    public private(set) lazy var longPressGR: UILongPressGestureRecognizer = {
        let gesture = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        gesture.delegate = self
        gesture.delaysTouchesBegan = true
        return gesture
    }()

    // MARK: - 滑动状态与禁用

    /// 当前滑动主方向。
    public private(set) var panDirection: PlayerPanDirection = .unknown
    /// 触摸落点左右半区。
    public private(set) var panLocation: PlayerPanLocation = .unknown
    /// 滑动过程中的移动方向。
    public private(set) var panMovingDirection: PlayerPanMovingDirection = .unknown
    /// 需要禁用的手势类型。
    public var disableTypes: PlayerDisableGestureTypes = .none
    /// 需要禁用的滑动方向。
    public var disablePanMovingDirection: PlayerDisablePanMovingDirection = .none

    /// 当前挂载的目标视图。
    private weak var targetView: UIView?

    // MARK: - 挂载

    /// 把手势挂到目标视图；单击会等待双击与滑动失败。
    public func addGesture(to view: UIView) {
        targetView = view
        view.isMultipleTouchEnabled = true
        singleTap.require(toFail: doubleTap)
        singleTap.require(toFail: panGR)
        [singleTap, doubleTap, panGR, pinchGR, longPressGR].forEach { view.addGestureRecognizer($0) }
    }

    /// 从目标视图移除全部手势。
    public func removeGesture(from view: UIView) {
        [singleTap, doubleTap, panGR, pinchGR, longPressGR].forEach { view.removeGestureRecognizer($0) }
    }

    // MARK: - 私有：识别回调

    @objc private func handleSingleTap() { singleTapped?(self) }

    @objc private func handleDoubleTap() { doubleTapped?(self) }

    /// 解析滑动方向与位移，并分发 began / changed / ended。
    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
        let translate = pan.translation(in: pan.view)
        let velocity = pan.velocity(in: pan.view)
        switch pan.state {
        case .began:
            panMovingDirection = .unknown
            let x = abs(velocity.x)
            let y = abs(velocity.y)
            if x > y { panDirection = .horizontal }
            else if x < y { panDirection = .vertical }
            else { panDirection = .unknown }
            beganPan?(self, panDirection, panLocation)
        case .changed:
            switch panDirection {
            case .horizontal: panMovingDirection = translate.x > 0 ? .right : .left
            case .vertical: panMovingDirection = translate.y > 0 ? .bottom : .top
            case .unknown: break
            }
            changedPan?(self, panDirection, panLocation, velocity)
        case .failed, .cancelled, .ended:
            endedPan?(self, panDirection, panLocation)
        default:
            break
        }
        pan.setTranslation(.zero, in: pan.view)
    }

    @objc private func handlePinch(_ pinch: UIPinchGestureRecognizer) {
        if pinch.state == .ended { pinched?(self, Float(pinch.scale)) }
    }

    @objc private func handleLongPress(_ longPress: UILongPressGestureRecognizer) {
        switch longPress.state {
        case .began: longPressed?(self, .began)
        case .changed: longPressed?(self, .changed)
        case .ended, .cancelled, .failed: longPressed?(self, .ended)
        default: break
        }
    }
}

// MARK: - UIGestureRecognizerDelegate

extension PlayerGestureControl: UIGestureRecognizerDelegate {
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer == panGR else { return true }
        let translation = panGR.translation(in: targetView)
        let x = abs(translation.x)
        let y = abs(translation.y)
        if x < y && disablePanMovingDirection.contains(.vertical) { return false }
        if x > y && disablePanMovingDirection.contains(.horizontal) { return false }
        return true
    }

    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var type = PlayerGestureType.unknown
        if gestureRecognizer == singleTap { type = .singleTap }
        else if gestureRecognizer == doubleTap { type = .doubleTap }
        else if gestureRecognizer == panGR { type = .pan }
        else if gestureRecognizer == pinchGR { type = .pinch }

        // 根据触点 x 更新左右半区（亮度/音量映射）
        let location = touch.location(in: touch.view)
        let width = targetView?.bounds.width ?? 0
        panLocation = location.x > width / 2 ? .right : .left

        // 按手势类型检查 disableTypes
        switch type {
        case .unknown:
            if gestureRecognizer == longPressGR && disableTypes.contains(.longPress) { return false }
        case .pan:
            if disableTypes.contains(.pan) { return false }
        case .pinch:
            if disableTypes.contains(.pinch) { return false }
        case .doubleTap:
            if disableTypes.contains(.doubleTap) { return false }
        case .singleTap:
            if disableTypes.contains(.singleTap) { return false }
        }

        // 最后交给宿主 triggerCondition 过滤
        if let triggerCondition { return triggerCondition(self, type, gestureRecognizer, touch) }
        return true
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        let owned = [singleTap, doubleTap, panGR, pinchGR]
        guard owned.contains(where: { $0 === otherGestureRecognizer }) else { return false }
        if gestureRecognizer == panGR {
            let translation = panGR.translation(in: targetView)
            let x = abs(translation.x)
            let y = abs(translation.y)
            if x < y && disablePanMovingDirection.contains(.vertical) { return true }
            if x > y && disablePanMovingDirection.contains(.horizontal) { return true }
        }
        return gestureRecognizer.numberOfTouches < 2
    }
}
