//
//  PlayerPreloadModels.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 12/4/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  跟焦预加载：条目、槽位态、网络档位与池配置。
//

import Foundation

/// 预加载池中的一条候选媒体；`id` 为业务主键（如 vid），勿用会变的 CDN URL 当键。
public struct PlayerPreloadItem: Equatable {
    /// 业务标识（vid 等）。
    public let id: String
    /// 当前用于 load 的媒体描述。
    public let media: PlayerMedia

    /// 创建预加载条目。
    public init(id: String, media: PlayerMedia) {
        self.id = id
        self.media = media
    }
}

/// 单个预加载槽位对外状态。
public enum PlayerPreloadSlotState: Equatable {
    /// 空闲或已回收。
    case idle
    /// 正在 load / 缓冲未达标。
    case loading
    /// 已缓冲到目标秒数，可 promote 出首帧。
    case ready
    /// 加载失败。
    case failed
}

/// 预加载用的网络档位（由 `ZHHNetworkPathMonitor` 映射，或自定义 Provider 提供）。
public enum PlayerNetworkTier: Equatable {
    /// Wi-Fi / 有线等较好链路。
    case wifi
    /// 较好蜂窝（如 4G/5G）。
    case goodCellular
    /// 较弱蜂窝（如 2G/3G）或明示弱网。
    case poorCellular
    /// 离线。
    case offline
    /// 尚未识别。
    case unknown
}

/// 某一网络档位下的预加载限额。
public struct PlayerPreloadTierLimits: Equatable {
    /// 当前之后最多预载条数（不含当前播放）。
    public var maxPreloadCount: Int
    /// 单条目标可播缓冲（秒）。
    public var targetBufferDuration: TimeInterval
    /// 同时 load 的上限。
    public var maxConcurrentLoads: Int

    /// 创建限额；条数与并发会钳制为非负。
    public init(maxPreloadCount: Int, targetBufferDuration: TimeInterval, maxConcurrentLoads: Int) {
        self.maxPreloadCount = max(0, maxPreloadCount)
        self.targetBufferDuration = max(0, targetBufferDuration)
        self.maxConcurrentLoads = max(0, maxConcurrentLoads)
    }
}

/// 预加载池配置。
public struct PlayerPreloadConfiguration: Equatable {
    /// Wi-Fi 限额（默认后 5 条 × 约 5 秒）。
    public var wifi: PlayerPreloadTierLimits
    /// 较好蜂窝限额。
    public var goodCellular: PlayerPreloadTierLimits
    /// 弱蜂窝限额。
    public var poorCellular: PlayerPreloadTierLimits
    /// 离线限额（默认全 0）。
    public var offline: PlayerPreloadTierLimits
    /// 未知网络时使用的限额（偏保守）。
    public var unknown: PlayerPreloadTierLimits
    /// 传给各预载 Session 的前向缓冲提示（秒）。
    public var preferredForwardBufferDuration: TimeInterval
    /// 正式播放 Session 的配置模板（promote 后套用）。
    public var playingConfiguration: PlayerConfiguration
    /// 预载 Session 的配置模板（静音、不抢音频会话、不 autoplay）。
    public var preloadConfiguration: PlayerConfiguration

    /// 默认对齐「后 5 条 × 约 5 秒」，弱网自动降档。
    public init(
        wifi: PlayerPreloadTierLimits = .init(maxPreloadCount: 5, targetBufferDuration: 5, maxConcurrentLoads: 2),
        goodCellular: PlayerPreloadTierLimits = .init(maxPreloadCount: 4, targetBufferDuration: 5, maxConcurrentLoads: 2),
        poorCellular: PlayerPreloadTierLimits = .init(maxPreloadCount: 2, targetBufferDuration: 3, maxConcurrentLoads: 1),
        offline: PlayerPreloadTierLimits = .init(maxPreloadCount: 0, targetBufferDuration: 0, maxConcurrentLoads: 0),
        unknown: PlayerPreloadTierLimits = .init(maxPreloadCount: 3, targetBufferDuration: 4, maxConcurrentLoads: 1),
        preferredForwardBufferDuration: TimeInterval = 5,
        playingConfiguration: PlayerConfiguration = .feedPlaying(),
        preloadConfiguration: PlayerConfiguration = .feedPreload()
    ) {
        self.wifi = wifi
        self.goodCellular = goodCellular
        self.poorCellular = poorCellular
        self.offline = offline
        self.unknown = unknown
        self.preferredForwardBufferDuration = max(0, preferredForwardBufferDuration)
        self.playingConfiguration = playingConfiguration
        self.preloadConfiguration = preloadConfiguration
    }

    /// 默认配置。
    public static let `default` = PlayerPreloadConfiguration()

    /// 按档位取限额。
    public func limits(for tier: PlayerNetworkTier) -> PlayerPreloadTierLimits {
        switch tier {
        case .wifi: return wifi
        case .goodCellular: return goodCellular
        case .poorCellular: return poorCellular
        case .offline: return offline
        case .unknown: return unknown
        }
    }
}

public extension PlayerConfiguration {
    /// 竖滑正式播放：业务显式 `play`，记住前向约 5 秒缓冲。
    static func feedPlaying(bufferDuration: TimeInterval = 5) -> PlayerConfiguration {
        PlayerConfiguration(
            autoplay: false,
            pauseWhenAppResignActive: true,
            resumeWhenAppBecomeActive: true,
            configuresAudioSession: true,
            preferredForwardBufferDuration: bufferDuration,
            isMuted: false,
            resumePlayRecord: false,
            loop: true,
            updatesNowPlayingInfo: false
        )
    }

    /// 竖滑预载槽：静音、不 autoplay、不抢音频会话 / Now Playing。
    static func feedPreload(bufferDuration: TimeInterval = 5) -> PlayerConfiguration {
        PlayerConfiguration(
            autoplay: false,
            pauseWhenAppResignActive: true,
            resumeWhenAppBecomeActive: false,
            configuresAudioSession: false,
            preferredForwardBufferDuration: bufferDuration,
            isMuted: true,
            resumePlayRecord: false,
            loop: false,
            updatesNowPlayingInfo: false
        )
    }
}
