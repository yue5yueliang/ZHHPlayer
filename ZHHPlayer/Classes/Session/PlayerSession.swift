//
//  PlayerSession.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  单媒体播放会话：状态机、播放意图与播放引擎之间的唯一协调点。
//

import AVFoundation
import MediaPlayer
import UIKit

/// 单媒体播放会话。
///
/// 职责：维护播放状态，转发引擎事件，处理系统通知带来的暂停 / 恢复。
/// 用法：注入 `PlayerEngine`（如 `AVPlayerManager`），再由 `PlayerHost` 挂载 `videoView`。
@MainActor
public final class PlayerSession {
    // MARK: - 进度记忆

    /// 进度记忆容量上限（LRU 近似：超出时清空再写当前条）。
    private static let playRecordLimit = 50
    /// 同一 URL 的播放进度记忆（秒）；仅当 `resumePlayRecord` 开启时读写。
    private static var playRecords: [String: TimeInterval] = [:]
    /// 音频会话配置队列：`setCategory` / `setActive` 离开主线程，避免 iOS 27 Hang 警告。
    private static let audioSessionQueue = DispatchQueue(label: "zhh.player.audio-session", qos: .userInitiated)

    // MARK: - 依赖与状态

    /// 注入的播放引擎；会话只依赖协议。
    public let engine: PlayerEngine
    /// 当前会话策略；可通过 `updateConfiguration` 整体替换。
    public private(set) var configuration: PlayerConfiguration
    /// 会话状态机的唯一真相来源。
    public private(set) var state: PlayerState = .idle
    /// 引擎视频区的便捷入口，供 Host 挂到 `containerView`。
    public var videoView: UIView { engine.videoView }

    // MARK: - 进度只读

    /// 当前播放时间（秒）。
    public var currentTime: TimeInterval { engine.currentTime }
    /// 总时长（秒）。
    public var duration: TimeInterval { engine.duration }
    /// 已缓冲到的时间点（秒）。
    public var bufferTime: TimeInterval { engine.bufferTime }
    /// 播放进度 0...1。
    public var progress: Float {
        guard duration > 0 else { return 0 }
        return Float(currentTime / duration)
    }
    /// 缓冲进度 0...1。
    public var bufferProgress: Float {
        guard duration > 0 else { return 0 }
        return Float(min(bufferTime / duration, 1))
    }

    // MARK: - 播放参数

    /// 播放器实例音量。
    public var volume: Float {
        get { engine.volume }
        set {
            engine.volume = min(max(0, newValue), 1)
            var next = configuration
            next.volume = engine.volume
            configuration = next
        }
    }
    /// 是否静音。
    public var isMuted: Bool {
        get { engine.isMuted }
        set {
            engine.isMuted = newValue
            var next = configuration
            next.isMuted = newValue
            configuration = next
        }
    }
    /// 播放速率。
    public var rate: Float {
        get { engine.rate }
        set {
            engine.rate = newValue == 0 ? 1 : newValue
            var next = configuration
            next.rate = engine.rate
            configuration = next
        }
    }
    /// 画面缩放模式。
    public var scalingMode: PlayerScalingMode {
        get { engine.scalingMode }
        set {
            engine.scalingMode = newValue
            var next = configuration
            next.scalingMode = newValue
            configuration = next
        }
    }

    // MARK: - 内部状态

    /// 事件订阅表；键为取消用 UUID。
    private var observers: [UUID: (PlayerEvent) -> Void] = [:]
    /// 当前加载的媒体；停止后为 nil。
    private var currentMedia: PlayerMedia?
    /// 下一次 paused 事件携带的原因。
    private var pendingPauseReason: PlayerPauseReason = .user
    /// 是否因生命周期 / 打断而应在恢复后继续播放。
    private var shouldResumeAfterLifecycle = false
    /// 系统通知观察者。
    private let notificationObserver = PlaybackNotificationObserver()
    /// 是否已注册远程播控，避免重复 addTarget。
    private var didEnableRemoteCommands = false
    /// 本次 load 是否已发过 `preloadSatisfied`，避免缓冲进度重复回调。
    private var didEmitPreloadSatisfied = false

    // MARK: - 初始化

    /// 创建会话并绑定引擎事件与系统通知。
    public init(engine: PlayerEngine, configuration: PlayerConfiguration = .default) {
        self.engine = engine
        self.configuration = configuration
        engine.eventHandler = { [weak self] event in self?.receive(event) }
        engine.volume = configuration.volume ?? engine.volume
        engine.isMuted = configuration.isMuted
        engine.rate = configuration.rate
        engine.scalingMode = configuration.scalingMode
        notificationObserver.handler = { [weak self] event in self?.handlePlaybackNotification(event) }
        notificationObserver.start()
    }

    // 会话释放时引擎随之释放；显式 `stop()` 只属于可观察的业务生命周期，
    // 不从析构器调用主线程隔离 API。
    deinit {}

    // MARK: - 配置与加载

    /// 整体替换会话策略，并同步到当前内核的音量 / 静音 / 速率 / 缩放。
    public func updateConfiguration(_ configuration: PlayerConfiguration) {
        self.configuration = configuration
        engine.volume = configuration.volume ?? engine.volume
        engine.isMuted = configuration.isMuted
        engine.rate = configuration.rate
        engine.scalingMode = configuration.scalingMode
    }

    /// 加载新媒体会明确结束旧会话，避免旧内核的异步事件污染新状态。
    public func load(_ media: PlayerMedia) {
        guard media.url.isFileURL || media.url.scheme?.hasPrefix("http") == true else {
            transition(to: .failed(media, .invalidMedia(media.url)))
            return
        }

        rememberProgressIfNeeded()
        configureAudioSessionIfNeeded()

        // 按需合并 URL 进度记忆到 startTime
        var resolved = media
        if configuration.resumePlayRecord, media.startTime <= 0,
           let record = Self.playRecords[media.url.absoluteString], record > 0 {
            resolved = PlayerMedia(url: media.url, title: media.title, headers: media.headers, startTime: record)
        }

        // 停旧内核并进入 loading
        engine.stop()
        currentMedia = resolved
        shouldResumeAfterLifecycle = false
        didEmitPreloadSatisfied = false
        transition(to: .loading(resolved))
        engine.load(resolved, configuration: configuration)
    }

    // MARK: - 播控

    /// 开始或恢复播放；无媒体时忽略。
    public func play() {
        guard currentMedia != nil else { return }
        shouldResumeAfterLifecycle = false
        engine.play()
    }

    /// 暂停播放并记录原因。
    public func pause(reason: PlayerPauseReason = .user) {
        guard currentMedia != nil else { return }
        pendingPauseReason = reason
        if reason == .user { shouldResumeAfterLifecycle = false }
        engine.pause()
    }

    /// 停止播放并回到空闲；必要时写入进度记忆。
    public func stop() {
        rememberProgressIfNeeded()
        engine.stop()
        currentMedia = nil
        shouldResumeAfterLifecycle = false
        transition(to: .idle)
        if configuration.updatesNowPlayingInfo {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        }
    }

    /// 回到开头并播放。
    public func replay() {
        guard currentMedia != nil else { return }
        shouldResumeAfterLifecycle = false
        engine.replay()
    }

    /// 跳转到指定时间；非法时间直接失败回调。
    public func seek(to time: TimeInterval, completion: @escaping (Result<Void, PlayerError>) -> Void = { _ in }) {
        guard time.isFinite, time >= 0 else {
            completion(.failure(.seekFailed(description: "Seek time must be a finite, non-negative value.")))
            return
        }
        engine.seek(to: time, completion: completion)
    }

    // MARK: - 截图与进度记忆

    /// 同步截取当前画面。
    public func thumbnailImageAtCurrentTime() -> UIImage? {
        engine.thumbnailImageAtCurrentTime()
    }

    /// 异步截取指定时刻画面。
    public func thumbnailImage(at time: TimeInterval, handler: @escaping (UIImage?) -> Void) {
        engine.thumbnailImage(at: time, handler: handler)
    }

    /// 清除指定 URL 的播放进度记忆；传 nil 清除全部。
    public static func clearPlayRecords(for url: URL? = nil) {
        if let url {
            playRecords.removeValue(forKey: url.absoluteString)
        } else {
            playRecords.removeAll()
        }
    }

    // MARK: - 事件订阅

    /// 订阅返回取消闭包；调用方无需了解观察者的存储方式。
    @discardableResult
    public func observe(_ handler: @escaping (PlayerEvent) -> Void) -> () -> Void {
        let identifier = UUID()
        observers[identifier] = handler
        handler(.stateChanged(state))
        return { [weak self] in self?.observers.removeValue(forKey: identifier) }
    }

    // MARK: - 私有：引擎事件

    /// 将引擎事件投影为会话状态 / 公共事件。
    private func receive(_ event: PlayerEngineEvent) {
        guard let media = currentMedia else { return }
        switch event {
        case .ready:
            transition(to: .ready(media))
            if configuration.autoplay { engine.play() }
        case .playing:
            transition(to: .playing(media))
        case .paused:
            // 播完后 AVPlayer 常再进 paused；忽略以免覆盖 ended。
            if case .ended = state { return }
            transition(to: .paused(media, reason: pendingPauseReason))
        case let .buffering(isBuffering):
            if isBuffering {
                transition(to: .buffering(media))
            } else if case .buffering = state {
                // 缓冲结束回到播放中；若实际已暂停，内核会再发 paused。
                transition(to: .playing(media))
            }
        case let .timeUpdated(current, duration):
            emit(.timeUpdated(current: current, duration: duration))
            updateNowPlayingElapsed(current: current, duration: duration)
        case let .buffered(time):
            emit(.buffered(time))
            // 缓冲达到配置的前向目标时发一次，供预加载池 / 业务判断「可出首帧段」
            if !didEmitPreloadSatisfied,
               configuration.preferredForwardBufferDuration > 0,
               time >= configuration.preferredForwardBufferDuration {
                didEmitPreloadSatisfied = true
                emit(.preloadSatisfied(buffered: time))
            }
        case let .presentationSizeChanged(size):
            emit(.presentationSizeChanged(size))
        case .ended:
            if configuration.resumePlayRecord {
                Self.playRecords.removeValue(forKey: media.url.absoluteString)
            }
            if configuration.loop {
                replay()
                return
            }
            transition(to: .ended(media))
            updateNowPlayingPlaybackState()
        case let .failed(error):
            transition(to: .failed(media, error))
            updateNowPlayingPlaybackState()
        }
        // playing / paused / ready / buffering 也刷新 Now Playing 播控态
        switch event {
        case .playing, .paused, .ready, .buffering:
            updateNowPlayingInfoIfNeeded()
            updateNowPlayingPlaybackState()
        default:
            break
        }
    }

    // MARK: - 私有：系统通知

    /// 按配置处理前后台与音频打断。
    private func handlePlaybackNotification(_ event: PlaybackNotificationEvent) {
        switch event {
        case .willResignActive:
            guard configuration.pauseWhenAppResignActive, state.isActivelyPlaying else { return }
            shouldResumeAfterLifecycle = true
            pause(reason: .appLifecycle)
        case .didBecomeActive:
            guard configuration.resumeWhenAppBecomeActive, shouldResumeAfterLifecycle else { return }
            shouldResumeAfterLifecycle = false
            play()
        case .interruptionBegan:
            guard state.isActivelyPlaying else { return }
            shouldResumeAfterLifecycle = true
            pause(reason: .interruption)
        case let .interruptionEnded(shouldResume):
            guard shouldResume, shouldResumeAfterLifecycle else { return }
            shouldResumeAfterLifecycle = false
            play()
        case .oldAudioRouteUnavailable:
            guard state.isActivelyPlaying else { return }
            pause(reason: .interruption)
        }
    }

    // MARK: - 私有：辅助

    /// 在启用进度记忆时写入当前时间。
    private func rememberProgressIfNeeded() {
        guard configuration.resumePlayRecord, let media = currentMedia else { return }
        let time = engine.currentTime
        guard time.isFinite, time > 0 else { return }
        let key = media.url.absoluteString
        if Self.playRecords[key] == nil, Self.playRecords.count >= Self.playRecordLimit {
            Self.playRecords.removeAll(keepingCapacity: true)
        }
        Self.playRecords[key] = time
    }

    /// 按配置写入锁屏 / 控制中心 Now Playing 元数据。
    private func updateNowPlayingInfoIfNeeded() {
        guard configuration.updatesNowPlayingInfo, let media = currentMedia else { return }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPMediaItemPropertyTitle] = media.title ?? media.url.lastPathComponent
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = engine.currentTime
        info[MPMediaItemPropertyPlaybackDuration] = engine.duration
        info[MPNowPlayingInfoPropertyPlaybackRate] = state.isActivelyPlaying ? Double(engine.rate) : 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        remoteCommandCenterEnabledIfNeeded()
    }

    /// 仅刷新进度，避免每 tick 重写标题。
    private func updateNowPlayingElapsed(current: TimeInterval, duration: TimeInterval) {
        guard configuration.updatesNowPlayingInfo else { return }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = current
        info[MPMediaItemPropertyPlaybackDuration] = duration
        info[MPNowPlayingInfoPropertyPlaybackRate] = state.isActivelyPlaying ? Double(engine.rate) : 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// 同步 Now Playing 播控速率。
    private func updateNowPlayingPlaybackState() {
        guard configuration.updatesNowPlayingInfo else { return }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPNowPlayingInfoPropertyPlaybackRate] = state.isActivelyPlaying ? Double(engine.rate) : 0
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = engine.currentTime
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// 注册一次远程播控（播 / 停）；避免重复 addTarget。
    private func remoteCommandCenterEnabledIfNeeded() {
        guard !didEnableRemoteCommands else { return }
        didEnableRemoteCommands = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause(reason: .user) }
            return .success
        }
    }

    /// 按配置激活播放用音频会话；失败不阻断播放。
    private func configureAudioSessionIfNeeded() {
        guard configuration.configuresAudioSession else { return }
        // 主线程同步激活会触发系统警告；会话失败仍不阻断后续 load
        Self.audioSessionQueue.async {
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(.playback, mode: .moviePlayback)
                try session.setActive(true)
            } catch {
                // 音频会话失败不阻断播放；业务可通过事件侧日志自行处理。
            }
        }
    }

    /// 状态变化时通知所有观察者。
    private func transition(to newState: PlayerState) {
        guard state != newState else { return }
        state = newState
        emit(.stateChanged(newState))
    }

    /// 广播公共事件。
    private func emit(_ event: PlayerEvent) {
        observers.values.forEach { $0(event) }
    }
}
