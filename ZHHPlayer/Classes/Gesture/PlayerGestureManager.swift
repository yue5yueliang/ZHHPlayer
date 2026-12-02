//
//  PlayerGestureManager.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  手势意图管理：单击交给 UI，双击播控，水平 seek，竖直调亮度 / 音量。
//

import AVFoundation
import MediaPlayer
import UIKit

/// 手势意图管理器。
///
/// 职责：把 `PlayerGestureControl` 的原始手势解释成播控 / seek / 亮度 / 音量。
/// 用法：注入 `PlayerSession`，再 `attach(to:)` 到控制栏或播放容器。
@MainActor
public final class PlayerGestureManager {
    // MARK: - 依赖

    /// 绑定的播放会话。
    public let session: PlayerSession
    /// 底层手势识别控制。
    public let gestureControl = PlayerGestureControl()

    // MARK: - 回调

    /// 单击回调；通常用于显示 / 隐藏控制栏。
    public var onSingleTap: (() -> Void)?
    /// 水平滑动 seek 过程回调（目标时间、总时长）。
    public var onSeekPreview: ((TimeInterval, TimeInterval) -> Void)?
    /// 水平滑动结束；`nil` 表示取消预览。
    public var onSeekEnded: ((TimeInterval?) -> Void)?
    /// 亮度变化 0...1。
    public var onBrightnessChanged: ((CGFloat) -> Void)?
    /// 系统音量变化 0...1。
    public var onVolumeChanged: ((CGFloat) -> Void)?

    // MARK: - 行为配置

    /// 水平滑动结束后是否自动恢复播放；默认 true。
    public var seeksToPlay = true

    // MARK: - 内部状态

    /// 当前挂载容器。
    private weak var targetView: UIView?
    /// 水平滑动累计的目标时间。
    private var seekAccumulator: TimeInterval = 0
    /// 开始水平滑动前是否在播放。
    private var wasPlayingBeforeSeek = false
    /// 隐藏的系统音量条，用于改写系统音量。
    private lazy var systemVolumeView: MPVolumeView = {
        let view = MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 100, height: 100))
        return view
    }()

    // MARK: - 初始化

    /// 绑定会话并注册手势回调。
    public init(session: PlayerSession) {
        self.session = session
        bindGestures()
    }

    // MARK: - 挂载

    /// 把手势挂到容器；重复调用会先从旧容器移除。
    public func attach(to view: UIView) {
        if let targetView { gestureControl.removeGesture(from: targetView) }
        targetView = view
        gestureControl.addGesture(to: view)
    }

    /// 移除手势。
    public func detach() {
        guard let targetView else { return }
        gestureControl.removeGesture(from: targetView)
        self.targetView = nil
    }

    // MARK: - 私有：绑定与播控

    /// 把手势回调接到业务解释。
    private func bindGestures() {
        gestureControl.singleTapped = { [weak self] _ in self?.onSingleTap?() }
        gestureControl.doubleTapped = { [weak self] _ in self?.togglePlayback() }
        gestureControl.beganPan = { [weak self] _, direction, _ in self?.handleBeganPan(direction) }
        gestureControl.changedPan = { [weak self] _, direction, location, velocity in
            self?.handleChangedPan(direction: direction, location: location, velocity: velocity)
        }
        gestureControl.endedPan = { [weak self] _, direction, _ in self?.handleEndedPan(direction) }
        // 双指捏合：放大偏填充，缩回适应（与常见播放器一致）
        gestureControl.pinched = { [weak self] _, scale in
            self?.session.scalingMode = scale > 1 ? .aspectFill : .aspectFit
        }
    }

    /// 双击切换播放 / 暂停 / 重播。
    private func togglePlayback() {
        if case .ended = session.state {
            session.replay()
        } else if case .playing = session.state {
            session.pause()
        } else {
            session.play()
        }
    }

    // MARK: - 私有：滑动解释

    /// 水平滑动开始：记录起点与播放态。
    private func handleBeganPan(_ direction: PlayerPanDirection) {
        guard direction == .horizontal else { return }
        seekAccumulator = session.currentTime
        wasPlayingBeforeSeek = session.state.isActivelyPlaying
    }

    /// 水平滑动预览 seek；竖直左半区调亮度，右半区调音量。
    private func handleChangedPan(direction: PlayerPanDirection, location: PlayerPanLocation, velocity: CGPoint) {
        switch direction {
        case .horizontal:
            let duration = session.duration
            guard duration > 0 else { return }
            seekAccumulator += TimeInterval(velocity.x) / 200
            seekAccumulator = min(max(0, seekAccumulator), duration)
            guard velocity.x != 0 else { return }
            onSeekPreview?(seekAccumulator, duration)
        case .vertical:
            if location == .left {
                let next = min(max(0, UIScreen.main.brightness - CGFloat(velocity.y) / 10_000), 1)
                UIScreen.main.brightness = next
                onBrightnessChanged?(next)
            } else if location == .right {
                let next = min(max(0, systemVolume - Float(velocity.y) / 10_000), 1)
                systemVolume = next
                onVolumeChanged?(CGFloat(next))
            }
        case .unknown:
            break
        }
    }

    /// 水平滑动结束：提交 seek，并按策略恢复播放。
    private func handleEndedPan(_ direction: PlayerPanDirection) {
        guard direction == .horizontal else { return }
        let target = seekAccumulator
        let duration = session.duration
        seekAccumulator = 0
        guard duration > 0 else {
            onSeekEnded?(nil)
            return
        }
        onSeekEnded?(target)
        let shouldResume = wasPlayingBeforeSeek || seeksToPlay
        session.seek(to: target) { [weak self] _ in
            if shouldResume { self?.session.play() }
        }
    }

    /// 读写系统输出音量（经隐藏 `MPVolumeView`）。
    private var systemVolume: Float {
        get { AVAudioSession.sharedInstance().outputVolume }
        set {
            if systemVolumeView.superview == nil {
                let window = targetView?.window ?? UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .flatMap(\.windows)
                    .first { $0.isKeyWindow }
                window?.addSubview(systemVolumeView)
            }
            guard let slider = systemVolumeView.subviews.compactMap({ $0 as? UISlider }).first else { return }
            slider.value = newValue
        }
    }
}
