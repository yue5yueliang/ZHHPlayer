//
//  PlaybackNotificationObserver.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  系统通知观察：前后台、音频打断、耳机拔出等；只向会话报告事实，不直接操作引擎。
//

import AVFoundation
import UIKit

/// 会话关心的系统通知事件。
enum PlaybackNotificationEvent {
    /// App 即将失活（进后台 / 锁屏等）。
    case willResignActive
    /// App 重新激活。
    case didBecomeActive
    /// 音频打断开始。
    case interruptionBegan
    /// 音频打断结束；`shouldResume` 来自系统选项。
    case interruptionEnded(shouldResume: Bool)
    /// 旧音频路由不可用（如拔出耳机）。
    case oldAudioRouteUnavailable
}

/// 封装前后台、音频打断与耳机拔出等系统通知。
///
/// 职责：只把系统事实转成 `PlaybackNotificationEvent`；不直接操作引擎。
/// 用法：由 `PlayerSession` 持有，在 `start()` 后通过 `handler` 接收事件。
@MainActor
final class PlaybackNotificationObserver {
    // MARK: - 回调

    /// 系统通知事件回调；由会话注入。
    var handler: ((PlaybackNotificationEvent) -> Void)?

    // MARK: - 状态

    /// 是否已注册观察，避免重复 `addObserver`。
    private var isObserving = false

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - 公开 API

    /// 开始监听系统通知；重复调用是安全的。
    func start() {
        guard !isObserving else { return }
        isObserving = true
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(willResignActive), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(didBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(interruption(_:)), name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(routeChange(_:)), name: AVAudioSession.routeChangeNotification, object: nil)
    }

    /// 停止监听；会话不再需要系统事件时调用。
    func stop() {
        guard isObserving else { return }
        isObserving = false
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - 通知处理

    @objc private func willResignActive() { handler?(.willResignActive) }

    @objc private func didBecomeActive() { handler?(.didBecomeActive) }

    /// 解析音频打断类型与结束选项。
    @objc private func interruption(_ notification: Notification) {
        let raw = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue ?? 0
        guard let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            handler?(.interruptionBegan)
        case .ended:
            let optionsRaw = (notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            handler?(.interruptionEnded(shouldResume: options.contains(.shouldResume)))
        @unknown default:
            break
        }
    }

    /// 仅在旧设备不可用（如拔出耳机）时上报。
    @objc private func routeChange(_ notification: Notification) {
        let raw = (notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue ?? 0
        guard let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable { handler?(.oldAudioRouteUnavailable) }
    }
}
