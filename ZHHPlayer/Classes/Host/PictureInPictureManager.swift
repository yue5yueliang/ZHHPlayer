//
//  PictureInPictureManager.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  系统画中画管理器（AVPictureInPicture）；与应用内 SmallFloatWindowManager 职责不同。
//

import AVFoundation
import AVKit
import UIKit

/// 系统画中画管理器。
///
/// 职责：基于引擎提供的 `pictureInPicturePlayerLayer` 启停 `AVPictureInPictureController`。
/// 用法：需已在播放中且播放层已挂到窗口；与应用内小悬浮窗 `SmallFloatWindowManager` 职责不同。
@MainActor
public final class PictureInPictureManager: NSObject {
    // MARK: - 状态与回调

    /// 当前是否处于系统画中画。
    public private(set) var isActive = false
    /// 画中画激活状态变化。
    public var onActiveChanged: ((Bool) -> Void)?
    /// 系统不支持或无法启动时的失败回调。
    public var onStartFailed: ((String) -> Void)?

    // MARK: - 内部依赖

    /// 提供画中画播放层的引擎。
    private weak var engine: PlayerEngine?
    /// 系统画中画控制器。
    private var pipController: AVPictureInPictureController?
    /// 延迟 start 的 work item，避免刚创建即失败。
    private var startWorkItem: DispatchWorkItem?

    // MARK: - 能力查询

    /// 是否支持系统画中画。
    public static var isSupported: Bool {
        AVPictureInPictureController.isPictureInPictureSupported()
    }

    // MARK: - 初始化

    /// 绑定任意实现了画中画层能力的引擎。
    public init(engine: PlayerEngine) {
        self.engine = engine
        super.init()
    }

    deinit {
        startWorkItem?.cancel()
    }

    // MARK: - 公开 API

    /// 启动系统画中画。需已在播放中，且播放层已挂到窗口。
    public func start(after delay: TimeInterval = 0.35) {
        guard Self.isSupported else {
            onStartFailed?("当前设备不支持系统画中画")
            return
        }
        guard let layer = engine?.pictureInPicturePlayerLayer else {
            onStartFailed?("当前引擎不支持系统画中画")
            return
        }
        guard layer.player != nil else {
            onStartFailed?("尚未加载播放内容")
            return
        }

        // 系统要求播放中才能进入 PiP。
        if layer.player?.rate == 0 {
            layer.player?.play()
        }

        guard let controller = AVPictureInPictureController(playerLayer: layer) else {
            onStartFailed?("无法创建画中画控制器")
            return
        }
        controller.delegate = self
        if #available(iOS 14.2, *) {
            controller.canStartPictureInPictureAutomaticallyFromInline = false
        }
        pipController = controller

        startWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let pip = self.pipController else { return }
            guard pip.isPictureInPicturePossible else {
                self.onStartFailed?("当前无法启动画中画，请确认正在播放且画面已显示")
                return
            }
            pip.startPictureInPicture()
        }
        startWorkItem = work
        // 新建 controller 后稍延迟再 start，避免刚创建即失败。
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// 结束系统画中画。
    public func stop() {
        startWorkItem?.cancel()
        startWorkItem = nil
        guard let pipController, pipController.isPictureInPictureActive else { return }
        pipController.stopPictureInPicture()
    }

    // MARK: - 私有

    /// 同步激活态并回调。
    private func updateActive(_ active: Bool) {
        isActive = active
        onActiveChanged?(active)
    }
}

// MARK: - AVPictureInPictureControllerDelegate

extension PictureInPictureManager: AVPictureInPictureControllerDelegate {
    public func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        updateActive(true)
    }

    public func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        updateActive(false)
    }

    public func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: Error
    ) {
        updateActive(false)
        onStartFailed?(error.localizedDescription)
    }
}
