//
//  DouyinControlView.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  短视频业务控制层：UI（细进度 / 加载 / SeekHud / 暂停图标）全在 Demo；播放状态来自 PlayerSession。
//

import UIKit
import SnapKit
import ZHHPlayer

/// 短视频控制层（Demo 自研 UI，作为 overlay 叠在播放容器上）。
///
/// 职责：
/// - 单击切换播放 / 暂停；暂停时中央显示 `icon_play_pause`
/// - 视频区底部细进度 + 抖音式加载（`DemoDouyinProgressView`）
/// - 长按快进：宽三等分，左右 2x、中间不触发；SeekHud 装在 VC 底部 TabBar 占位区
///
/// 用法：`bind(session:)` 订阅播放事件，`installSeekHud(in:)` 挂到底部栏，切源时 `resetControlView()`；
/// 封面由播放容器（Cell 封面图）承担，本层不再持有封面。
final class DouyinControlView: UIView {

    // MARK: - 属性

    /// 关联播放会话
    private(set) weak var session: PlayerSession?

    /// 中央播控图标（短视频用 `icon_play_pause`；仅展示，点击由手势层处理）
    private let playButton: UIButton = {
        let button = UIButton(type: .custom)
        button.isUserInteractionEnabled = false
        button.setImage(UIImage(named: "icon_play_pause"), for: .normal)
        return button
    }()

    /// Demo 自绘细进度（含加载动画）；贴在视频区底边
    private let progressView = DemoDouyinProgressView()

    /// 长按快进盖层（装到 VC 底部 TabBar 占位，高度与之一致）
    private let seekHudView = DemoSeekHudView()

    /// 手势识别（单击 / 长按）
    private let gestureControl = PlayerGestureControl()

    /// 长按快进倍率
    private let holdSpeed: Float = 2.0

    /// 松手后恢复的倍率
    private var restoredSpeed: Float = 1.0

    /// 当前是否处于左右区长按快进
    private var isHoldingSpeed = false

    /// 触觉反馈
    private let impactFeedback = UIImpactFeedbackGenerator(style: .medium)

    /// 取消会话订阅
    private var cancelObservation: (() -> Void)?

    // MARK: - 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        setupConstraints()
        setupGestures()
        resetControlView()
        impactFeedback.prepare()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        cancelObservation?()
    }

    // MARK: - 对外方法

    /// 绑定会话并订阅加载 / 进度事件
    func bind(session: PlayerSession) {
        cancelObservation?()
        self.session = session
        cancelObservation = session.observe { [weak self] event in
            self?.handle(event)
        }
    }

    /// 把 SeekHud 装进底部 TabBar 占位容器（高度由宿主约束为 TabBar 高）
    func installSeekHud(in host: UIView) {
        seekHudView.removeFromSuperview()
        host.addSubview(seekHudView)
        seekHudView.snp.remakeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    /// 重置：隐藏中央图标与快进盖层，进度归零
    func resetControlView() {
        endHoldingSpeedIfNeeded()
        playButton.isHidden = true
        progressView.reset()
    }
}

// MARK: - 布局

private extension DouyinControlView {

    func setupUI() {
        addSubview(playButton)
        addSubview(progressView)
    }

    func setupConstraints() {
        playButton.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.size.equalTo(100)
        }
        // 进度贴视频区底边（视频区下方另有 TabBar 占位）
        progressView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalTo(2)
        }
    }

    /// 安装单击 / 长按；禁用拖动、捏合与双击（短视频竖滑由 MediaScroll 负责）
    func setupGestures() {
        gestureControl.disableTypes = [.pan, .pinch, .doubleTap]
        gestureControl.disablePanMovingDirection = .all

        // 长按仅左右 1/3 生效；其它手势放行
        gestureControl.triggerCondition = { [weak self] control, _, recognizer, touch in
            guard let self, recognizer === control.longPressGR else { return true }
            return self.isLongPressSpeedZone(touch.location(in: self), in: self.bounds)
        }
        gestureControl.singleTapped = { [weak self] _ in self?.handleSingleTap() }
        gestureControl.longPressed = { [weak self] _, state in self?.handleLongPress(state) }
        gestureControl.addGesture(to: self)
    }
}

// MARK: - 播放事件

private extension DouyinControlView {

    /// 会话事件：加载动画与进度
    func handle(_ event: PlayerEvent) {
        switch event {
        case let .stateChanged(state):
            // 准备 / 缓冲时由 Demo 进度条演加载动画
            switch state {
            case .loading, .buffering:
                progressView.startLoading()
            default:
                progressView.stopLoading()
            }
        case .timeUpdated:
            progressView.progress = session?.progress ?? 0
        default:
            break
        }
    }
}

// MARK: - 手势与长按快进（左右 1/3）

private extension DouyinControlView {

    /// 屏幕宽度三等分：左右可快进，中间不可
    func isLongPressSpeedZone(_ point: CGPoint, in bounds: CGRect) -> Bool {
        guard bounds.width > 0 else { return false }
        let third = bounds.width / 3
        return point.x < third || point.x > third * 2
    }

    /// 单击：播放 / 暂停切换，暂停时露出中央图标
    func handleSingleTap() {
        guard let session, !isHoldingSpeed else { return }
        if session.state.isActivelyPlaying {
            session.pause()
            playButton.isHidden = false
            playButton.transform = CGAffineTransform(scaleX: 1.5, y: 1.5)
            UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn, animations: {
                self.playButton.transform = .identity
            })
        } else {
            session.play()
            playButton.isHidden = true
        }
    }

    /// 长按开始进入快进，结束恢复倍率
    func handleLongPress(_ state: PlayerLongPressState) {
        if state == .began {
            updateHoldingSpeed(true)
            return
        }
        if state == .ended {
            endHoldingSpeedIfNeeded()
        }
    }

    /// 进入 / 结束长按快进
    func updateHoldingSpeed(_ holding: Bool) {
        guard isHoldingSpeed != holding else { return }
        isHoldingSpeed = holding
        guard let session else { return }

        if holding {
            restoredSpeed = session.rate == 0 ? 1.0 : session.rate
            if !session.state.isActivelyPlaying {
                session.play()
                playButton.isHidden = true
            }
            session.rate = holdSpeed
            seekHudView.update(speed: holdSpeed)
            seekHudView.setVisible(true, animated: true)
            seekHudView.playAppearFeedback()
            impactFeedback.impactOccurred(intensity: 0.9)
            impactFeedback.prepare()
        } else {
            session.rate = restoredSpeed
            seekHudView.setVisible(false, animated: true)
            seekHudView.stopAppearFeedback()
        }
    }

    /// 切集 / 重置时强制结束快进
    func endHoldingSpeedIfNeeded() {
        updateHoldingSpeed(false)
    }
}
