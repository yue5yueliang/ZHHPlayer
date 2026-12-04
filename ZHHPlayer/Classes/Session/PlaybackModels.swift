//
//  PlaybackModels.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  播放领域模型（Media / State / Event / Error 等）；不依赖控制栏或具体引擎实现。
//

import Foundation
import CoreGraphics

/// 一个可播放媒体及其播放时所需的不可变描述。
public struct PlayerMedia: Hashable {
    /// 媒体地址。
    public let url: URL
    /// 可选的展示标题；播放内核不会解释此字段。
    public let title: String?
    /// HTTP 请求头。仅由支持 HTTP 资源的播放内核使用。
    public let headers: [String: String]
    /// 起播前优先跳转到的时间（秒）；为 0 表示从头播放。
    public let startTime: TimeInterval

    /// 创建媒体描述；`startTime` 会钳制为非负。
    public init(url: URL, title: String? = nil, headers: [String: String] = [:], startTime: TimeInterval = 0) {
        self.url = url
        self.title = title
        self.headers = headers
        self.startTime = max(0, startTime)
    }
}

/// 暂停原因必须被记录，避免「后台暂停」和「用户暂停」混为同一种状态。
public enum PlayerPauseReason: Equatable {
    /// 用户主动暂停。
    case user
    /// 前后台切换导致的生命周期暂停。
    case appLifecycle
    /// 音频打断（来电、其他 App 抢占等）。
    case interruption
    /// 缓冲导致的临时暂停语义。
    case buffering
    /// 被新媒体替换而结束旧会话。
    case replaced
}

/// 视频画面相对容器的缩放模式（作用于 `videoView` 内 Layer，与控制栏安全区布局解耦）。
public enum PlayerScalingMode: Equatable {
    /// 适应：等比完整显示，可能留黑边（常见默认）。
    case aspectFit
    /// 填充：等比铺满容器，可能裁剪。
    case aspectFill
    /// 拉伸：铺满容器，不保持比例。
    case fill
}

/// 播放会话的唯一真相来源。
public enum PlayerState: Equatable {
    /// 空闲，未加载任何媒体。
    case idle
    /// 正在加载指定媒体。
    case loading(PlayerMedia)
    /// 资源就绪，尚未进入播放。
    case ready(PlayerMedia)
    /// 播放中。
    case playing(PlayerMedia)
    /// 已暂停，并携带原因。
    case paused(PlayerMedia, reason: PlayerPauseReason)
    /// 缓冲中（仍属可恢复的播放语义）。
    case buffering(PlayerMedia)
    /// 播放到结尾。
    case ended(PlayerMedia)
    /// 失败；媒体可能为空（如非法 URL）。
    case failed(PlayerMedia?, PlayerError)

    /// 当前关联的媒体；空闲状态没有媒体。
    public var media: PlayerMedia? {
        switch self {
        case .idle: return nil
        case let .loading(media), let .ready(media), let .playing(media),
             let .buffering(media), let .ended(media): return media
        case let .paused(media, _): return media
        case let .failed(media, _): return media
        }
    }

    /// 是否处于可恢复的播放中语义（含缓冲）。
    public var isActivelyPlaying: Bool {
        switch self {
        case .playing, .buffering: return true
        default: return false
        }
    }
}

/// 库对底层 AVFoundation/IJK 等错误的稳定语义。
public enum PlayerError: Error, Equatable {
    /// 媒体地址非法或不受支持。
    case invalidMedia(URL)
    /// 资源加载失败。
    case assetLoadingFailed(description: String)
    /// 播放过程失败。
    case playbackFailed(description: String)
    /// Seek 失败。
    case seekFailed(description: String)
    /// 引擎内部故障。
    case engineFailure(description: String)

    /// 将系统错误映射为稳定语义。
    static func from(_ error: Error, operation: PlayerErrorOperation) -> PlayerError {
        let description = (error as NSError).localizedDescription
        switch operation {
        case .assetLoading: return .assetLoadingFailed(description: description)
        case .playback: return .playbackFailed(description: description)
        case .seek: return .seekFailed(description: description)
        }
    }
}

/// 错误映射时的操作上下文。
enum PlayerErrorOperation {
    /// 资源加载阶段。
    case assetLoading
    /// 播放阶段。
    case playback
    /// Seek 阶段。
    case seek
}

/// 状态之外的高频或一次性事件。UI 应订阅事件，而不是探查播放内核。
public enum PlayerEvent {
    /// 会话状态变化。
    case stateChanged(PlayerState)
    /// 周期进度更新。
    case timeUpdated(current: TimeInterval, duration: TimeInterval)
    /// 缓冲到达时间点（秒）。
    case buffered(TimeInterval)
    /// 预加载缓冲已达到目标秒数（由预加载池根据配置判定后也可自行使用）。
    case preloadSatisfied(buffered: TimeInterval)
    /// 视频呈现尺寸变化。
    case presentationSizeChanged(CGSize)
}

/// 播放会话的策略配置。配置在初始化时传入，运行中通过 `PlayerSession.updateConfiguration` 整体替换。
public struct PlayerConfiguration: Equatable {
    /// 是否在资源准备完成后立即播放。
    public var autoplay: Bool
    /// 周期进度事件的最小间隔。
    public var timeUpdateInterval: TimeInterval
    /// 进入后台 / 失活时是否自动暂停。
    public var pauseWhenAppResignActive: Bool
    /// 回到前台时，若上次因生命周期暂停则是否自动恢复。
    public var resumeWhenAppBecomeActive: Bool
    /// 是否由会话配置 `AVAudioSession`（playback + 激活）。
    public var configuresAudioSession: Bool
    /// 预加载前向缓冲时长（秒）；内核可不支持时忽略。
    public var preferredForwardBufferDuration: TimeInterval
    /// 播放器实例音量，范围 0...1；`nil` 表示沿用系统默认。
    public var volume: Float?
    /// 是否静音（仅影响播放器实例）。
    public var isMuted: Bool
    /// 播放速率，建议 0.5...2。
    public var rate: Float
    /// 画面缩放模式。
    public var scalingMode: PlayerScalingMode
    /// 是否记忆同一 URL 的播放进度，下次 load 时自动续播。
    public var resumePlayRecord: Bool
    /// 播完后是否自动从头循环。
    public var loop: Bool
    /// 是否同步系统 Now Playing / 锁屏控制中心信息。
    public var updatesNowPlayingInfo: Bool

    /// 创建会话策略；时间 / 音量等会做基本钳制。
    public init(
        autoplay: Bool = true,
        timeUpdateInterval: TimeInterval = 0.25,
        pauseWhenAppResignActive: Bool = true,
        resumeWhenAppBecomeActive: Bool = true,
        configuresAudioSession: Bool = true,
        preferredForwardBufferDuration: TimeInterval = 5,
        volume: Float? = nil,
        isMuted: Bool = false,
        rate: Float = 1,
        scalingMode: PlayerScalingMode = .aspectFit,
        resumePlayRecord: Bool = false,
        loop: Bool = false,
        updatesNowPlayingInfo: Bool = false
    ) {
        self.autoplay = autoplay
        self.timeUpdateInterval = max(0.05, timeUpdateInterval)
        self.pauseWhenAppResignActive = pauseWhenAppResignActive
        self.resumeWhenAppBecomeActive = resumeWhenAppBecomeActive
        self.configuresAudioSession = configuresAudioSession
        self.preferredForwardBufferDuration = max(0, preferredForwardBufferDuration)
        self.volume = volume.map { min(max(0, $0), 1) }
        self.isMuted = isMuted
        self.rate = rate == 0 ? 1 : rate
        self.scalingMode = scalingMode
        self.resumePlayRecord = resumePlayRecord
        self.loop = loop
        self.updatesNowPlayingInfo = updatesNowPlayingInfo
    }

    /// 默认策略（自动播放、前后台暂停恢复、配置音频会话）。
    public static let `default` = PlayerConfiguration()
}
