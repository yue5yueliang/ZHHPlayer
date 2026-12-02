//
//  DemoWeChatControlView.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  微信朋友圈控制层：UI 对齐旧版；绑定改为 PlayerSession。
//

import UIKit
import ZHHPlayer

/// 微信朋友圈样式控制层，移植自 ZFWeChatControlView。
///
/// 职责：列表内联时只保留加载圈，点击一次通知宿主进入竖屏全屏；其余手势全部屏蔽。
/// 用法：`bind(session:)` 后作为列表 overlay；全屏期间宿主改用 `PlayerControlView`，并调用
/// `updateFullscreenMode(true)` 让本层不再响应单击。
final class DemoWeChatControlView: UIView {

    // MARK: - 属性

    /// 关联播放会话
    private(set) weak var session: PlayerSession?

    /// 内联单击回调（宿主据此进入竖屏全屏）
    var onSingleTap: (() -> Void)?

    /// 是否处于全屏（全屏时本层不响应单击）
    private var isFullscreenDisplay = false

    /// 加载圈（带网速）
    private let activity = ZHHLoadingView()

    /// 手势识别（仅保留单击）
    private let gestureControl = PlayerGestureControl()

    /// 取消会话订阅
    private var cancelObservation: (() -> Void)?

    // MARK: - 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(activity)
        setupGestures()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        cancelObservation?()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        activity.frame = CGRect(x: 0, y: 0, width: 80, height: 80)
        activity.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    // MARK: - 对外方法

    /// 绑定会话并订阅加载状态
    func bind(session: PlayerSession) {
        cancelObservation?()
        self.session = session
        cancelObservation = session.observe { [weak self] event in
            guard case let .stateChanged(state) = event else { return }
            self?.updateLoading(for: state)
        }
    }

    /// 同步全屏态：全屏时单击交给全屏控制层
    func updateFullscreenMode(_ isFullscreen: Bool) {
        isFullscreenDisplay = isFullscreen
        if isFullscreen {
            activity.stopAnimating()
        } else if let state = session?.state {
            // 退出全屏后按当前状态补回加载圈
            updateLoading(for: state)
        }
    }
}

// MARK: - 手势

private extension DemoWeChatControlView {

    /// 只响应非全屏单击；拖动 / 捏合 / 双击 / 长按全部禁用
    func setupGestures() {
        gestureControl.disableTypes = [.pan, .pinch, .doubleTap, .longPress]
        gestureControl.disablePanMovingDirection = .all
        gestureControl.triggerCondition = { [weak self] _, _, _, _ in
            guard let self else { return false }
            return !self.isFullscreenDisplay
        }
        gestureControl.singleTapped = { [weak self] _ in
            guard let self, !self.isFullscreenDisplay else { return }
            self.onSingleTap?()
        }
        gestureControl.addGesture(to: self)
    }

    /// 准备 / 缓冲时显示加载圈，其余状态停止
    func updateLoading(for state: PlayerState) {
        guard !isFullscreenDisplay else { return }
        switch state {
        case .loading, .buffering:
            activity.startAnimating()
        default:
            activity.stopAnimating()
        }
    }
}
