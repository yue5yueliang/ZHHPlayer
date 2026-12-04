//
//  PlayerHost.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  视频区归属管理：列表 / 全屏 / 小窗通过它迁移 `videoView`，避免多方同时改层级。
//

import UIKit

/// 视频区归属管理器。
///
/// 职责：把 `PlayerSession.videoView` 挂到指定 `containerView` 并铺满。
/// 用法：列表、全屏、小窗切换容器时都走 `attach(to:)` / `detach()`；预加载 `promote` 后用 `replaceSession` 换绑。
@MainActor
public final class PlayerHost {
    // MARK: - 依赖与状态

    /// 绑定的播放会话；`replaceSession` 可换绑（预加载 promote）。
    public private(set) var session: PlayerSession
    /// 当前挂载容器（壳）；未挂载时为 nil。
    public private(set) weak var containerView: UIView?

    /// 本 Host 创建的铺满约束；`detach` 时统一拆除。
    private var constraints: [NSLayoutConstraint] = []

    // MARK: - 初始化

    /// 创建 Host；`videoView` 仍留在会话侧，直到 `attach`。
    public init(session: PlayerSession) {
        self.session = session
    }

    // 容器释放会一并释放视频区；迁移和解除挂载应由明确的生命周期调用完成。
    deinit {}

    // MARK: - 公开 API

    /// 换绑 Session（预加载 `promote` 后用）。
    ///
    /// 先卸下旧 `videoView`，再绑新会话；若原先已有容器则自动重新 `attach`，避免黑一下。
    public func replaceSession(_ session: PlayerSession) {
        let container = containerView
        detach()
        self.session = session
        if let container {
            attach(to: container)
        }
    }

    /// 将稳定的 `videoView` 迁入容器并铺满。重复挂载同一容器不会重复创建约束。
    public func attach(to containerView: UIView) {
        guard self.containerView !== containerView || session.videoView.superview !== containerView else { return }
        detach()

        let videoView = session.videoView
        videoView.translatesAutoresizingMaskIntoConstraints = false
        // 视频区永远沉底，避免盖住宿主事先加好的控制栏等覆盖物。
        containerView.insertSubview(videoView, at: 0)
        constraints = [
            videoView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            videoView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            videoView.topAnchor.constraint(equalTo: containerView.topAnchor),
            videoView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ]
        NSLayoutConstraint.activate(constraints)
        self.containerView = containerView
    }

    /// 只解除本 Host 创建的约束；不停止会话，便于随后迁移到另一个容器。
    public func detach() {
        NSLayoutConstraint.deactivate(constraints)
        constraints.removeAll()
        session.videoView.removeFromSuperview()
        containerView = nil
    }
}
