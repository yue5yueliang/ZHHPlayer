//
//  SmallFloatWindowManager.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  应用内可拖动小悬浮窗；把 Host 画面迁入/迁出，非系统画中画。
//
import UIKit

/// 应用内小悬浮窗管理器。
///
/// 职责：在页面内展示可拖动小窗，并把 `PlayerHost` 的 `videoView` 迁入 / 迁出。
/// 用法：列表滑出可视区时可与 `ListPlaybackManager` 配合；与系统 `PictureInPictureManager` 职责不同。
@MainActor
public final class SmallFloatWindowManager: NSObject {
    // MARK: - 依赖与状态

    /// 负责迁移 `videoView` 的 Host。
    public let host: PlayerHost
    /// 小窗是否正在展示。
    public private(set) var isVisible = false
    /// 可见性变化回调。
    public var onVisibilityChanged: ((Bool) -> Void)?
    /// 用户点击关闭按钮；若设置则由其负责收尾（如停播），不再走默认 `hide()`。
    public var onCloseTap: (() -> Void)?

    /// `show` 时记录的原容器，供 `hide` 默认迁回。
    private weak var originalContainer: UIView?
    /// 当前小窗外壳。
    private var smallFloatWindow: SmallFloatWindow?

    // MARK: - 初始化

    /// 绑定 Host；小窗显示前不会改动层级。
    public init(host: PlayerHost) { self.host = host }

    // MARK: - 公开 API

    /// 在指定容器内展示可拖动小窗，并把 `videoView` 迁入小窗。
    public func show(in container: UIView, size: CGSize = CGSize(width: 180, height: 101), margin: CGFloat = 16) {
        guard !isVisible else { return }
        originalContainer = host.containerView
        let view = SmallFloatWindow(frame: CGRect(origin: .zero, size: size))
        view.closeAction = { [weak self] in
            guard let self else { return }
            if let onCloseTap {
                onCloseTap()
            } else {
                hide()
            }
        }
        view.center = CGPoint(x: container.bounds.maxX - margin - size.width / 2,
                            y: container.bounds.maxY - margin - size.height / 2)
        container.addSubview(view)
        host.attach(to: view.playerContainerView)
        smallFloatWindow = view
        isVisible = true
        onVisibilityChanged?(true)
    }

    /// 关闭小窗。
    ///
    /// - Parameter container: 指定 Host 迁回的容器；`nil` 时回到 `show` 时的原容器。
    public func hide(attachTo container: UIView? = nil) {
        guard isVisible else {
            if let container { host.attach(to: container) }
            return
        }
        if let container {
            host.attach(to: container)
        } else if let originalContainer {
            host.attach(to: originalContainer)
        } else {
            host.detach()
        }
        removeFloatWindowChrome()
        onVisibilityChanged?(false)
    }

    /// 关闭小窗并卸下 Host，不迁回原容器（用户点关闭 / 列表 stop 时使用）。
    public func hideAndDetach() {
        guard isVisible else {
            host.detach()
            return
        }
        host.detach()
        removeFloatWindowChrome()
        onVisibilityChanged?(false)
    }

    /// 仅拆除小窗外壳，不改动 Host 挂载。
    private func removeFloatWindowChrome() {
        smallFloatWindow?.removeFromSuperview()
        smallFloatWindow = nil
        isVisible = false
        originalContainer = nil
    }
}

// MARK: - 小窗视图

/// 应用内可拖动小悬浮窗外壳。
private final class SmallFloatWindow: UIView {
    /// 供 Host 挂载 `videoView` 的容器。
    let playerContainerView = UIView()
    /// 关闭按钮回调。
    var closeAction: (() -> Void)?

    /// 拖动手势开始时的中心点。
    private var panStartCenter: CGPoint = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        layer.cornerRadius = 8
        clipsToBounds = true
        playerContainerView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(playerContainerView)
        let closeButton = UIButton(type: .system)
        closeButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        closeButton.tintColor = .white
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        addSubview(closeButton)
        NSLayoutConstraint.activate([
            playerContainerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            playerContainerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            playerContainerView.topAnchor.constraint(equalTo: topAnchor),
            playerContainerView.bottomAnchor.constraint(equalTo: bottomAnchor),
            closeButton.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4)
        ])
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan(_:))))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func close() { closeAction?() }

    /// 在父视图范围内拖动，并钳制不越界。
    @objc private func pan(_ gesture: UIPanGestureRecognizer) {
        guard let superview else { return }
        switch gesture.state {
        case .began: panStartCenter = center
        case .changed, .ended:
            let translation = gesture.translation(in: superview)
            let x = min(max(bounds.width / 2, panStartCenter.x + translation.x), superview.bounds.width - bounds.width / 2)
            let y = min(max(bounds.height / 2, panStartCenter.y + translation.y), superview.bounds.height - bounds.height / 2)
            center = CGPoint(x: x, y: y)
        default: break
        }
    }
}
