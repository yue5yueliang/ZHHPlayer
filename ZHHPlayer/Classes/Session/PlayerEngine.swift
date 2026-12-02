//
//  PlayerEngine.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  可插拔播放引擎协议：只约定解码 / 画面输出；具体后端由 Manager 实现（如 AVPlayerManager，后续可接 IJK）。
//

import AVFoundation
import UIKit

/// 可插拔播放引擎。
///
/// 职责：媒体解码与画面输出，并向会话上报 `PlayerEngineEvent`；不关心列表、全屏、小窗、控制栏。
/// 用法：由 `AVPlayerManager` 等具体 Manager 实现；`PlayerSession` 只依赖本协议，切换引擎时替换注入即可。
/// 命名约定：协议用 Engine，具体实现用 Manager。
@MainActor
public protocol PlayerEngine: AnyObject {
    // MARK: - 视频视图与事件

    /// 应被 `PlayerHost` 挂到 `containerView` 上的稳定视频区（纯画面，不含控制栏）。
    var videoView: UIView { get }
    /// 引擎只向会话报告强类型事件，不直接操作 UI。
    var eventHandler: ((PlayerEngineEvent) -> Void)? { get set }
    /// 供系统画中画使用的播放层；不支持时为 nil。
    var pictureInPicturePlayerLayer: AVPlayerLayer? { get }

    // MARK: - 播放参数

    /// 播放器实例音量，范围 0...1。
    var volume: Float { get set }
    /// 是否静音（仅影响播放器实例）。
    var isMuted: Bool { get set }
    /// 播放速率；暂停中设置不应意外拉起播放。
    var rate: Float { get set }
    /// 画面缩放模式。
    var scalingMode: PlayerScalingMode { get set }

    // MARK: - 进度只读

    /// 当前播放时间（秒）。
    var currentTime: TimeInterval { get }
    /// 总时长（秒）；未知时为 0。
    var duration: TimeInterval { get }
    /// 已缓冲到的时间点（秒）。
    var bufferTime: TimeInterval { get }

    // MARK: - 播控

    /// 加载新媒体并按配置准备播放。
    func load(_ media: PlayerMedia, configuration: PlayerConfiguration)
    /// 开始或恢复播放。
    func play()
    /// 暂停播放。
    func pause()
    /// 停止并释放当前资源。
    func stop()
    /// 跳转到指定时间。
    func seek(to time: TimeInterval, completion: @escaping (Result<Void, PlayerError>) -> Void)
    /// 回到开头并继续播放。
    func replay()

    // MARK: - 截图

    /// 同步获取当前帧截图；不支持时返回 nil。
    func thumbnailImageAtCurrentTime() -> UIImage?
    /// 异步获取指定时刻截图；不支持时回调 nil。
    func thumbnailImage(at time: TimeInterval, handler: @escaping (UIImage?) -> Void)
}

public extension PlayerEngine {
    /// 默认不支持系统画中画。
    var pictureInPicturePlayerLayer: AVPlayerLayer? { nil }

    /// 默认不支持同步截图。
    func thumbnailImageAtCurrentTime() -> UIImage? { nil }

    /// 默认不支持异步截图，直接回调 nil。
    func thumbnailImage(at time: TimeInterval, handler: @escaping (UIImage?) -> Void) { handler(nil) }
}

/// 引擎私有事件；`PlayerSession` 负责把它投影成公共状态和事件。
public enum PlayerEngineEvent {
    /// 资源就绪，附带时长。
    case ready(duration: TimeInterval)
    /// 已进入播放。
    case playing
    /// 已暂停。
    case paused
    /// 缓冲状态变化；`true` 表示进入缓冲。
    case buffering(Bool)
    /// 周期进度。
    case timeUpdated(current: TimeInterval, duration: TimeInterval)
    /// 缓冲到达时间点（秒）。
    case buffered(TimeInterval)
    /// 视频呈现尺寸变化。
    case presentationSizeChanged(CGSize)
    /// 播放到结尾。
    case ended
    /// 引擎失败。
    case failed(PlayerError)
}
