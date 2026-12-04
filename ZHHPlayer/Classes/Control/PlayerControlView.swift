//
//  PlayerControlView.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  播放控制总壳：订 Session、选手势，并在竖/横两壳之间切换；子壳不直接碰 Session。
//

import UIKit

/// 播放控制总壳。
///
/// 职责：观察 `PlayerSession`，管理手势与共享浮层（封面 / 加载 / 失败 / 底进度 / seek 预览 / 音量亮度），
/// 并按全屏态切换 `PortraitControlView` / `LandscapeControlView`。
/// 用法：注入会话后加到播放容器上；封面经 `coverImageView` 由宿主自行设图；全屏进出对接 `LandscapeRotationManager`。
@MainActor
public final class PlayerControlView: UIView {
    // MARK: - 依赖

    /// 绑定的播放会话；仅总壳订阅。
    public let session: PlayerSession
    /// 手势管理器。
    public let gestureManager: PlayerGestureManager
    /// 竖屏控制壳。
    public let portraitControlView = PortraitControlView()
    /// 横屏控制壳。
    public let landscapeControlView = LandscapeControlView()

    // MARK: - 回调

    /// 点击全屏按钮；由宿主决定如何进入全屏。
    public var onFullscreenTap: (() -> Void)?
    /// 横屏返回 / 退出全屏。
    public var onExitFullscreenTap: (() -> Void)?
    /// 横屏锁屏切换。
    public var onLockTap: ((Bool) -> Void)?
    /// 失败重试；默认重新 load 当前媒体。
    public var onRetryTap: (() -> Void)?

    // MARK: - 行为配置

    /// 文案与外观；赋值后立即刷新失败按钮与底进度条。
    public var appearance = PlayerControlAppearance.default {
        didSet { applyAppearance() }
    }
    /// 控制栏自动隐藏时长；<=0 表示不自动隐藏。
    public var autoHiddenTimeInterval: TimeInterval = 2.5
    /// 显隐动画时长。
    public var autoFadeTimeInterval: TimeInterval = 0.25 {
        didSet {
            portraitControlView.autoFadeTimeInterval = autoFadeTimeInterval
            landscapeControlView.autoFadeTimeInterval = autoFadeTimeInterval
        }
    }
    /// seek 结束后是否强制播放。
    public var seekToPlay = false {
        didSet { gestureManager.seeksToPlay = seekToPlay }
    }
    /// 是否显示横屏自定义状态栏。
    public var showsCustomStatusBar = true {
        didSet { landscapeControlView.showsCustomStatusBar = showsCustomStatusBar }
    }
    /// 水平滑动 / 拖动时是否显示画面缩略图预览（默认开启）。
    public var showsSeekPreviewThumbnail = true {
        didSet { seekPreviewView.showsThumbnail = showsSeekPreviewThumbnail }
    }

    // MARK: - 展示态

    /// 当前是否处于横屏全屏展示态。
    public private(set) var isFullscreenDisplay = false
    /// 当前是否锁屏。
    public private(set) var isLockedScreen = false

    // MARK: - 封面

    /// 封面槽位：铺满控制层；宿主用 Kingfisher 等自行设图，勿移除或改约束。
    /// 显隐由播放状态管理（未出画显示，出画后隐藏）。
    public private(set) lazy var coverImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.backgroundColor = .black
        imageView.isUserInteractionEnabled = false
        return imageView
    }()

    // MARK: - 共享浮层

    /// 加载指示。
    private lazy var activity = ZHHLoadingView()
    /// 失败重试。
    private lazy var failButton: UIButton = {
        let button = UIButton(type: .system)
        button.isHidden = true
        button.addTarget(self, action: #selector(failButtonTapped), for: .touchUpInside)
        return button
    }()
    /// 控制栏隐藏时的底部细进度条。
    private lazy var bottomProgress: ZHHSliderView = {
        let slider = ZHHSliderView()
        slider.sliderHeight = 2.5
        slider.sliderRadius = 1.25
        slider.isHideSliderBlock = true
        slider.allowTapped = true
        slider.delegate = self
        slider.alpha = 0
        slider.isHidden = true
        return slider
    }()
    /// Seek 预览胶囊。
    private lazy var seekPreviewView = ZHHSeekPreviewView()
    /// 音量 / 亮度提示条。
    private lazy var volumeBrightnessView: ZHHVolumeBrightnessView = {
        let view = ZHHVolumeBrightnessView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        view.isHidden = true
        return view
    }()

    // MARK: - 内部状态

    /// 取消会话观察。
    private var cancelObservation: (() -> Void)?
    /// 控制栏是否可见。
    private var isControlVisible = true
    /// 加载中是否隐藏播停按钮。
    private var hidesPlayButtonForLoading = false {
        didSet {
            portraitControlView.hidesPlayButtonForLoading = hidesPlayButtonForLoading
            landscapeControlView.hidesPlayButtonForLoading = hidesPlayButtonForLoading
        }
    }
    /// 拖动进度条前是否在播放。
    private var wasPlayingBeforeSliderSeek = false
    /// 自动隐藏调度。
    private var hideWorkItem: DispatchWorkItem?
    /// 缓存总时长。
    private var duration: TimeInterval = 0
    /// Seek 缩略图请求序号，丢弃过期回调。
    private var seekPreviewRequestID = 0
    /// 上次发起取帧的时间，用于节流。
    private var lastSeekPreviewRequestDate = Date.distantPast

    // MARK: - 初始化

    /// 绑定会话，搭建竖/横壳与共享浮层。
    public init(session: PlayerSession) {
        self.session = session
        self.gestureManager = PlayerGestureManager(session: session)
        super.init(frame: .zero)
        setupUI()
        applyAppearance()
        bindChildControls()
        configureGestures()
        landscapeControlView.updateRate(session.rate)
        cancelObservation = session.observe { [weak self] event in self?.render(event) }
        resetControlView()
        showControlView(animated: false)
    }

    @available(*, unavailable, message: "Create PlayerControlView with a PlayerSession.")
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { cancelObservation?() }

    // MARK: - 公开 API

    /// 设置展示标题（同步到两壳）。
    public func setTitle(_ title: String?) {
        portraitControlView.setTitle(title)
        landscapeControlView.setTitle(title)
    }

    /// 切换竖屏 / 横屏全屏控制栏形态。
    public func updateFullscreenMode(_ isFullscreen: Bool) {
        guard isFullscreenDisplay != isFullscreen else {
            setNeedsLayout()
            return
        }

        // 形态与锁屏复位
        isFullscreenDisplay = isFullscreen
        if !isFullscreen {
            updateLockedScreen(false)
        }

        // 只显示对应壳，并启停横屏状态栏计时
        portraitControlView.isHidden = isFullscreen
        landscapeControlView.isHidden = !isFullscreen
        landscapeControlView.updateActive(isFullscreen)

        // 形态切换后同步控制栏显隐（不做过渡动画）
        showControlView(animated: false)
        setNeedsLayout()
    }

    /// 同步锁屏态：子壳 UI + 手势禁用。
    public func updateLockedScreen(_ locked: Bool) {
        isLockedScreen = locked
        landscapeControlView.updateLockedScreen(locked)

        // 锁屏仅保留单击显隐，避免误触 seek / 音量
        let disabledGestures: PlayerDisableGestureTypes = [.pan, .doubleTap, .pinch, .longPress]
        gestureManager.gestureControl.disableTypes = locked ? disabledGestures : .none
        setNeedsLayout()
    }

    /// 显示控制栏。
    public func showControls(animated: Bool = true) { showControlView(animated: animated) }

    /// 隐藏控制栏。
    public func hideControls(animated: Bool = true) { hideControlView(animated: animated) }

    public override func layoutSubviews() {
        super.layoutSubviews()

        // 封面与竖/横壳铺满；横屏壳同步缩放模式（决定是否按画面黑边内收）
        coverImageView.frame = bounds
        portraitControlView.frame = bounds
        landscapeControlView.frame = bounds
        landscapeControlView.scalingMode = session.scalingMode

        // 加载与失败居中
        activity.frame = CGRect(x: 0, y: 0, width: 80, height: 80)
        activity.zhh_centerX = zhh_centerX
        activity.zhh_centerY = zhh_centerY + 10
        failButton.frame = CGRect(x: 0, y: 0, width: 150, height: 30)
        failButton.center = center

        // 底细进度与音量亮度条
        let bottomProgressHitHeight: CGFloat = 16
        bottomProgress.frame = CGRect(x: 0, y: zhh_height - bottomProgressHitHeight, width: zhh_width, height: bottomProgressHitHeight)
        let insets = ZHHUtilities.safeAreaInsets(for: self)
        volumeBrightnessView.frame = CGRect(x: 0, y: max(insets.top + 10, 30), width: 170, height: 35)
        volumeBrightnessView.zhh_centerX = zhh_centerX

        // 同步 seek 预览胶囊位置
        layoutSeekPreviewIfNeeded()
    }

    public override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }
}

// MARK: - 搭建

private extension PlayerControlView {
    /// 挂上封面、两壳与共享浮层；默认只显示竖屏壳。
    func setupUI() {
        backgroundColor = .clear
        clipsToBounds = true
        // 封面在最底，控件与浮层叠在其上
        [coverImageView, portraitControlView, landscapeControlView, activity, failButton, bottomProgress, seekPreviewView, volumeBrightnessView].forEach(addSubview)

        // 初始形态与配置下发
        landscapeControlView.isHidden = true
        portraitControlView.autoFadeTimeInterval = autoFadeTimeInterval
        landscapeControlView.autoFadeTimeInterval = autoFadeTimeInterval
        landscapeControlView.showsCustomStatusBar = showsCustomStatusBar
        seekPreviewView.showsThumbnail = showsSeekPreviewThumbnail
    }

    /// 按 `appearance` 刷新失败按钮与底进度条颜色/文案。
    func applyAppearance() {
        failButton.setTitle(appearance.failureRetryTitle, for: .normal)
        failButton.setTitleColor(appearance.failureRetryTitleColor, for: .normal)
        failButton.titleLabel?.font = appearance.failureRetryFont
        failButton.backgroundColor = appearance.failureRetryBackgroundColor
        bottomProgress.maximumTrackTintColor = appearance.progressMaximumTrackColor
        bottomProgress.minimumTrackTintColor = appearance.progressMinimumTrackColor
        bottomProgress.bufferTrackTintColor = appearance.progressBufferTrackColor
    }

    /// 把子壳事件收到总壳，再驱动 Session / 对外回调。
    func bindChildControls() {
        // 竖屏
        portraitControlView.onPlayPauseTap = { [weak self] in self?.togglePlayback() }
        portraitControlView.onFullscreenTap = { [weak self] in self?.onFullscreenTap?() }
        portraitControlView.onSliderTouchBegan = { [weak self] value in self?.handleSliderTouchBegan(value) }
        portraitControlView.onSliderValueChanged = { [weak self] value in self?.handleSliderValueChanged(value) }
        portraitControlView.onSliderTouchEnded = { [weak self] value in self?.handleSliderTouchEnded(value) }
        portraitControlView.onSliderTapped = { [weak self] value in self?.handleSliderTapped(value) }

        // 横屏
        landscapeControlView.onPlayPauseTap = { [weak self] in self?.togglePlayback() }
        landscapeControlView.onBackTap = { [weak self] in self?.onExitFullscreenTap?() }
        landscapeControlView.onLockTap = { [weak self] locked in
            self?.updateLockedScreen(locked)
            self?.onLockTap?(locked)
            self?.showControlView(animated: true)
        }
        landscapeControlView.onRateTap = { [weak self] in self?.cyclePlaybackRate() }
        landscapeControlView.onSliderTouchBegan = { [weak self] value in self?.handleSliderTouchBegan(value) }
        landscapeControlView.onSliderValueChanged = { [weak self] value in self?.handleSliderValueChanged(value) }
        landscapeControlView.onSliderTouchEnded = { [weak self] value in self?.handleSliderTouchEnded(value) }
        landscapeControlView.onSliderTapped = { [weak self] value in self?.handleSliderTapped(value) }
    }

    /// 挂手势：控件命中区不抢手势；锁屏仅保留单击显隐。
    func configureGestures() {
        gestureManager.attach(to: self)
        gestureManager.seeksToPlay = seekToPlay

        // 滑杆 / 失败 / 锁 / 底进度上的触摸交给控件自己
        gestureManager.gestureControl.triggerCondition = { [weak self] (_: PlayerGestureControl, type: PlayerGestureType, _: UIGestureRecognizer, touch: UITouch) in
            guard let self else { return true }
            let point = touch.location(in: self)
            let sliderRect = self.activeSliderFrame()
            if sliderRect.contains(point) { return false }
            if !failButton.isHidden, failButton.frame.contains(point) { return false }
            if isFullscreenDisplay {
                let lockRect = landscapeControlView.lockButtonFrame(in: self)
                if !landscapeControlView.isHidden, lockRect.contains(point) { return false }
            }
            if type != .singleTap, !bottomProgress.isHidden, bottomProgress.frame.contains(point) { return false }
            if isLockedScreen && type != .singleTap { return false }
            return true
        }

        // 单击显隐
        gestureManager.onSingleTap = { [weak self] in
            guard let self else { return }
            isControlVisible ? hideControlView(animated: true) : showControlView(animated: true)
        }

        // 水平 seek 预览
        gestureManager.onSeekPreview = { [weak self] (current: TimeInterval, total: TimeInterval) in
            self?.updateSeekPreview(current: current, total: total)
        }
        gestureManager.onSeekEnded = { [weak self] (_: TimeInterval?) in
            self?.endSeekPreview(animated: true)
            self?.scheduleAutoFadeOutIfPlaying()
        }

        // 竖直亮度 / 音量
        gestureManager.onBrightnessChanged = { [weak self] (value: CGFloat) in
            self?.volumeBrightnessView.updateProgress(value, volumeBrightnessType: .brightness)
        }
        gestureManager.onVolumeChanged = { [weak self] (value: CGFloat) in
            self?.volumeBrightnessView.updateProgress(value, volumeBrightnessType: .volume)
        }
    }

    /// 当前用于锚定 seek 预览的滑杆：控制栏可见时用壳内滑杆，否则用底细进度。
    func activeSliderFrame() -> CGRect {
        if isFullscreenDisplay, !landscapeControlView.isHidden, landscapeControlView.isControlVisible {
            return landscapeControlView.sliderFrame(in: self)
        }
        if !isFullscreenDisplay, !portraitControlView.isHidden, portraitControlView.isControlVisible {
            return portraitControlView.sliderFrame(in: self)
        }
        return bottomProgress.convert(bottomProgress.bounds, to: self)
    }

    /// 当前可见壳是否在拖动。
    var isActiveDragging: Bool {
        isFullscreenDisplay ? landscapeControlView.isDragging : portraitControlView.isDragging
    }

    /// 当前可见壳的滑杆进度。
    var activeSliderValue: Float {
        isFullscreenDisplay ? landscapeControlView.sliderValue : portraitControlView.sliderValue
    }
}

// MARK: - 显隐

private extension PlayerControlView {
    /// 显示两壳控制栏，并收起底细进度。
    func showControlView(animated: Bool) {
        // 状态与自动隐藏
        isControlVisible = true
        scheduleAutoFadeOutIfPlaying()
        bottomProgress.isUserInteractionEnabled = false
        let fadeDuration = animated ? max(autoFadeTimeInterval + 0.06, 0.36) : 0

        // 无动画：直接切帧
        if !animated {
            bottomProgress.alpha = 0
            bottomProgress.isHidden = true
            portraitControlView.showControlView(animated: false)
            landscapeControlView.showControlView(animated: false)
            return
        }

        // 底细进度先淡出，再露出顶底栏
        if !bottomProgress.isHidden || bottomProgress.alpha > 0.01 {
            bottomProgress.isHidden = false
            UIView.animate(withDuration: fadeDuration, delay: 0, options: [.curveEaseIn, .beginFromCurrentState], animations: {
                self.bottomProgress.alpha = 0
            }, completion: { finished in
                guard finished, self.isControlVisible else { return }
                self.bottomProgress.isHidden = true
            })
        }

        // 底细进度淡出后，露出竖/横控制栏
        portraitControlView.showControlView(animated: animated)
        landscapeControlView.showControlView(animated: animated)
    }

    /// 隐藏两壳控制栏；动画结束后再淡入底细进度。
    func hideControlView(animated: Bool) {
        isControlVisible = false
        hideWorkItem?.cancel()

        // 无动画：立刻出底进度
        if !animated {
            portraitControlView.hideControlView(animated: false)
            landscapeControlView.hideControlView(animated: false)
            fadeInBottomProgress(duration: 0)
            return
        }

        // 先藏壳，再延迟淡入底进度，避免和顶底动画抢视线
        portraitControlView.hideControlView(animated: true)
        landscapeControlView.hideControlView(animated: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + autoFadeTimeInterval) { [weak self] in
            guard let self, !self.isControlVisible else { return }
            self.fadeInBottomProgress(duration: max(self.autoFadeTimeInterval + 0.06, 0.36))
        }
    }

    /// 控制栏隐藏后显示底部细进度，方便快速点选。
    func fadeInBottomProgress(duration: TimeInterval) {
        // 同步当前进度并可点
        bottomProgress.value = session.progress
        bottomProgress.bufferValue = session.bufferProgress
        bottomProgress.isHidden = false
        bottomProgress.isUserInteractionEnabled = true

        // 无动画：直接显示底细进度
        if duration <= 0 {
            bottomProgress.alpha = 1
            return
        }

        // 有动画：从透明淡入底细进度
        if bottomProgress.alpha < 0.05 { bottomProgress.alpha = 0 }
        UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
            self.bottomProgress.alpha = 1
        }
    }

    /// 仅在播放中且栏可见时预约自动隐藏。
    func scheduleAutoFadeOutIfPlaying() {
        hideWorkItem?.cancel()
        guard autoHiddenTimeInterval > 0, case .playing = session.state, isControlVisible else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, case .playing = self.session.state else { return }
            self.hideControlView(animated: true)
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + autoHiddenTimeInterval, execute: work)
    }

    /// 清空两壳与共享浮层的展示态。
    func resetControlView() {
        // 子壳
        portraitControlView.reset()
        landscapeControlView.reset()

        // 共享浮层
        bottomProgress.value = 0
        bottomProgress.bufferValue = 0
        failButton.isHidden = true
        volumeBrightnessView.isHidden = true
        seekPreviewView.reset()
        activity.stopAnimating()
        coverImageView.isHidden = false
    }
}

// MARK: - 状态渲染

private extension PlayerControlView {
    func render(_ event: PlayerEvent) {
        switch event {
        case let .stateChanged(state):
            render(state)
        case let .timeUpdated(current, duration):
            self.duration = duration
            guard !isActiveDragging, !bottomProgress.isdragging else { return }
            let currentText = ZHHUtilities.convertTimeSecond(Int(current))
            let totalText = ZHHUtilities.convertTimeSecond(Int(duration))
            portraitControlView.updateProgress(value: session.progress, buffer: session.bufferProgress, currentTimeText: currentText, totalTimeText: totalText)
            landscapeControlView.updateProgress(value: session.progress, buffer: session.bufferProgress, currentTimeText: currentText, totalTimeText: totalText)
            bottomProgress.value = session.progress
        case .buffered, .preloadSatisfied:
            portraitControlView.updateBuffer(session.bufferProgress)
            landscapeControlView.updateBuffer(session.bufferProgress)
            bottomProgress.bufferValue = session.bufferProgress
        case let .presentationSizeChanged(size):
            // 横屏控件区按片源比例计算 aspectFit 黑边
            guard size.width > 0, size.height > 0 else { return }
            landscapeControlView.videoPresentationSize = size
        }
    }

    func render(_ state: PlayerState) {
        // 标题与失败态
        switch state {
        case let .loading(media), let .ready(media), let .playing(media), let .buffering(media),
             let .ended(media), let .paused(media, _):
            if (portraitControlView.titleText ?? "").isEmpty {
                setTitle(media.title)
            }
            failButton.isHidden = true
        case .idle:
            failButton.isHidden = true
        case .failed:
            failButton.isHidden = false
            activity.stopAnimating()
            hidesPlayButtonForLoading = false
            showControlView(animated: true)
        }

        // 播停图标与自动隐藏
        switch state {
        case .playing:
            portraitControlView.updatePlaying(true)
            landscapeControlView.updatePlaying(true)
            scheduleAutoFadeOutIfPlaying()
        case .paused, .ready, .ended, .idle, .failed:
            portraitControlView.updatePlaying(false)
            landscapeControlView.updatePlaying(false)
            hideWorkItem?.cancel()
        case .loading, .buffering:
            break
        }

        // 加载环与中心按钮互斥
        switch state {
        case .loading, .buffering:
            activity.startAnimating()
            hidesPlayButtonForLoading = true
        default:
            activity.stopAnimating()
            hidesPlayButtonForLoading = false
        }

        // 封面：未出画前遮黑屏；出画 / 播放后隐藏
        switch state {
        case .loading, .idle, .failed:
            coverImageView.isHidden = false
        case .ready, .playing, .buffering, .paused, .ended:
            coverImageView.isHidden = true
        }

        // 播完强制露出控制栏，方便重播
        if case .ended = state { showControlView(animated: true) }
    }
}

// MARK: - Seek 与交互

private extension PlayerControlView {
    func togglePlayback() {
        if case .ended = session.state {
            session.replay()
        } else if case .playing = session.state {
            session.pause()
        } else {
            session.play()
        }
        showControlView(animated: true)
    }

    /// 横屏倍速循环：1.0 → 1.25 → 1.5 → 2.0 → 1.0。
    func cyclePlaybackRate() {
        let steps: [Float] = [1, 1.25, 1.5, 2]
        let current = session.rate
        let index = steps.firstIndex { abs($0 - current) < 0.01 }.map { ($0 + 1) % steps.count } ?? 0
        session.rate = steps[index]
        landscapeControlView.updateRate(session.rate)
        showControlView(animated: true)
    }

    /// 开始拖动：暂停自动隐藏，并记住松手前是否在播。
    func handleSliderTouchBegan(_ value: Float) {
        hideWorkItem?.cancel()
        portraitControlView.isDragging = true
        landscapeControlView.isDragging = true
        bottomProgress.isdragging = true
        wasPlayingBeforeSliderSeek = session.state.isActivelyPlaying
        _ = value
    }

    /// 拖动中：双壳时间与预览胶囊同步。
    func handleSliderValueChanged(_ value: Float) {
        guard duration > 0 else { return }
        let text = ZHHUtilities.convertTimeSecond(Int(duration * Double(value)))
        portraitControlView.updateSeekPreview(value: value, currentTimeText: text)
        landscapeControlView.updateSeekPreview(value: value, currentTimeText: text)
        bottomProgress.isdragging = true
        bottomProgress.value = value
        updateSeekPreview(current: duration * Double(value), total: duration)
    }

    /// 松手：收预览并提交 seek。
    func handleSliderTouchEnded(_ value: Float) {
        endSeekPreview(animated: true)
        seek(to: value)
    }

    /// 点击跳转：同样走 seek，并记录是否需恢复播放。
    func handleSliderTapped(_ value: Float) {
        wasPlayingBeforeSliderSeek = session.state.isActivelyPlaying
        let text = ZHHUtilities.convertTimeSecond(Int(duration * Double(value)))
        portraitControlView.updateSeekPreview(value: value, currentTimeText: text)
        landscapeControlView.updateSeekPreview(value: value, currentTimeText: text)
        seek(to: value)
    }

    /// 更新 seek 预览胶囊；可选拉缩略图。
    func updateSeekPreview(current: TimeInterval, total: TimeInterval) {
        // 同步双壳滑杆文案
        duration = total
        let value = total > 0 ? Float(current / total) : 0
        let text = ZHHUtilities.convertTimeSecond(Int(current))
        portraitControlView.updateSeekPreview(value: value, currentTimeText: text)
        landscapeControlView.updateSeekPreview(value: value, currentTimeText: text)
        bottomProgress.isdragging = true
        bottomProgress.value = value

        // 先显示再布局：layoutSeekPreviewIfNeeded 会跳过 hidden 视图，否则胶囊会停在旧 frame（叠在进度条上）
        seekPreviewView.showsThumbnail = showsSeekPreviewThumbnail
        let shouldFadeIn = seekPreviewView.isHidden || seekPreviewView.alpha < 0.05
        seekPreviewView.isHidden = false
        bringSubviewToFront(seekPreviewView)

        let timeText = "\(ZHHUtilities.convertTimeSecond(Int(current))) / \(ZHHUtilities.convertTimeSecond(Int(total)))"
        // 先上时间（及上一帧缩略图），避免等取帧时空胶囊
        seekPreviewView.update(timeText: timeText, offsetText: nil, image: nil)
        layoutSeekPreviewIfNeeded()
        fadeInSeekPreviewIfNeeded(shouldFadeIn)

        guard showsSeekPreviewThumbnail else { return }

        // 取帧节流约 120ms；过期回调丢弃
        let now = Date()
        guard now.timeIntervalSince(lastSeekPreviewRequestDate) >= 0.12 else { return }
        lastSeekPreviewRequestDate = now
        seekPreviewRequestID += 1
        let requestID = seekPreviewRequestID
        session.thumbnailImage(at: current) { [weak self] image in
            guard let self, requestID == self.seekPreviewRequestID, !self.seekPreviewView.isHidden else { return }
            self.seekPreviewView.update(timeText: timeText, offsetText: nil, image: image)
            self.layoutSeekPreviewIfNeeded()
        }
    }

    /// 首次出现时淡入；拖动中连续更新不再重播淡入。
    func fadeInSeekPreviewIfNeeded(_ shouldFadeIn: Bool) {
        if shouldFadeIn {
            seekPreviewView.alpha = 0
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.seekPreviewView.alpha = 1
            }
        } else {
            seekPreviewView.alpha = 1
        }
    }

    /// 结束预览并清拖动态。
    func endSeekPreview(animated: Bool) {
        portraitControlView.isDragging = false
        landscapeControlView.isDragging = false
        bottomProgress.isdragging = false

        // 取消进行中的取帧回调，避免松手后缩略图又闪回来
        seekPreviewRequestID += 1

        // 淡出后隐藏；勿只清文案又把 alpha 拉回 1，否则会留下空背景胶囊
        let hide = { self.seekPreviewView.reset() }
        guard animated, !seekPreviewView.isHidden, seekPreviewView.alpha > 0.01 else {
            hide()
            return
        }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseIn, .beginFromCurrentState], animations: {
            self.seekPreviewView.alpha = 0
        }, completion: { finished in
            guard finished else { return }
            hide()
        })
    }

    /// 预览胶囊贴在当前滑杆拇指上方（与进度条留出间距）。
    func layoutSeekPreviewIfNeeded() {
        guard !seekPreviewView.isHidden else { return }
        let size = seekPreviewView.preferredSize
        let sliderRect = activeSliderFrame()
        guard sliderRect.width > 0.5, sliderRect.height > 0.5 else { return }
        let centerX = sliderRect.minX + sliderRect.width * CGFloat(activeSliderValue)
        let x = min(max(8, centerX - size.width / 2), max(8, bounds.width - size.width - 8))
        let y = max(8, sliderRect.minY - size.height - 12)
        seekPreviewView.frame = CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// 按比例 seek；按策略决定是否恢复播放。
    func seek(to ratio: Float) {
        guard duration > 0 else {
            portraitControlView.isDragging = false
            landscapeControlView.isDragging = false
            return
        }

        // 松手后是否恢复播放
        let shouldResume = wasPlayingBeforeSliderSeek || seekToPlay
        session.seek(to: duration * Double(ratio)) { [weak self] _ in
            self?.portraitControlView.isDragging = false
            self?.landscapeControlView.isDragging = false
            self?.bottomProgress.isdragging = false
        }
        if shouldResume { session.play() }

        wasPlayingBeforeSliderSeek = false
        scheduleAutoFadeOutIfPlaying()
    }

    @objc func failButtonTapped() {
        if let onRetryTap {
            onRetryTap()
        } else if let media = session.state.media {
            session.load(media)
        }
    }
}

// MARK: - 底进度条代理

extension PlayerControlView: @preconcurrency ZHHSliderViewDelegate {
    /// 底细进度条按下。
    public func sliderTouchBegan(_ value: Float) { handleSliderTouchBegan(value) }
    /// 底细进度条拖动中。
    public func sliderValueDidChange(_ value: Float) { handleSliderValueChanged(value) }
    /// 底细进度条松手。
    public func sliderTouchEnded(_ value: Float) { handleSliderTouchEnded(value) }
    /// 底细进度条点击跳转。
    public func sliderTapped(_ value: Float) { handleSliderTapped(value) }
}
