//
//  MockPlayerEngine.swift
//  ZHHPlayer_Tests
//
//  Created by 桃色三岁 on 12/02/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  测试用引擎：记录播控调用，并可手动注入 PlayerEngineEvent。
//

import AVFoundation
import UIKit
import ZHHPlayer

/// 可注入事件的 Mock 引擎，供 Session 状态机单测使用。
@MainActor
final class MockPlayerEngine: PlayerEngine {
    // MARK: - PlayerEngine 表面

    let videoView = UIView()
    var eventHandler: ((PlayerEngineEvent) -> Void)?
    var pictureInPicturePlayerLayer: AVPlayerLayer? { nil }

    var volume: Float = 1
    var isMuted = false
    var rate: Float = 1
    var scalingMode: PlayerScalingMode = .aspectFit
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 100
    var bufferTime: TimeInterval = 0

    // MARK: - 调用记录

    private(set) var loadCount = 0
    private(set) var playCount = 0
    private(set) var pauseCount = 0
    private(set) var stopCount = 0
    private(set) var replayCount = 0
    private(set) var seekCount = 0
    private(set) var lastMedia: PlayerMedia?
    private(set) var lastConfiguration: PlayerConfiguration?

    // MARK: - PlayerEngine

    func load(_ media: PlayerMedia, configuration: PlayerConfiguration) {
        loadCount += 1
        lastMedia = media
        lastConfiguration = configuration
        currentTime = media.startTime
        volume = configuration.volume ?? volume
        isMuted = configuration.isMuted
        rate = configuration.rate
        scalingMode = configuration.scalingMode
    }

    func play() {
        playCount += 1
        eventHandler?(.playing)
    }

    func pause() {
        pauseCount += 1
        eventHandler?(.paused)
    }

    func stop() {
        stopCount += 1
        lastMedia = nil
    }

    func seek(to time: TimeInterval, completion: @escaping (Result<Void, PlayerError>) -> Void) {
        seekCount += 1
        currentTime = time
        completion(.success(()))
    }

    func replay() {
        replayCount += 1
        currentTime = 0
        play()
    }

    // MARK: - 测试辅助

    /// 向会话注入引擎事件。
    func emit(_ event: PlayerEngineEvent) {
        eventHandler?(event)
    }

    /// 清空调用计数，保留当前参数。
    func resetCallCounts() {
        loadCount = 0
        playCount = 0
        pauseCount = 0
        stopCount = 0
        replayCount = 0
        seekCount = 0
    }
}
