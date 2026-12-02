//
//  CustomControlView.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  自定义控制层：UI 对齐旧版；绑定改为 PlayerSession。
//

import UIKit
import ZHHPlayer

/// 自定义控制层，移植自 ZFCustomControlView。
///
/// 职责：顶部标题栏 + 中央播放暂停 + 底部时间 / 进度 / 全屏按钮 + 底部细进度条 + 加载圈 + 封面；
/// 工具栏支持动画显示 / 自动隐藏；单击切换工具栏、双击播放暂停、捏合切换视频填充模式。
/// 用法：`bind(session:)` 后设标题；封面经 `coverImageView` 由外部 Kingfisher 设置；全屏走 `onFullscreenTap`。
final class CustomControlView: UIView {

    // MARK: - 属性

    /// 关联播放会话
    weak var session: PlayerSession?

    /// 全屏按钮回调（由 VC 接 LandscapeRotationManager）
    var onFullscreenTap: (() -> Void)?

    /// 工具栏淡入淡出时长
    var autoFadeTimeInterval: TimeInterval = 0.2

    /// 工具栏自动隐藏延时
    var autoHiddenTimeInterval: TimeInterval = 2.5

    /// 是否处于全屏展示（影响安全区布局）
    private var isFullscreenDisplay = false

    /// 取消会话订阅
    private var cancelObservation: (() -> Void)?

    /// 手势（单击 / 双击 / 捏合）
    private let gestureControl = PlayerGestureControl()

    /// 顶部工具栏
    private let topToolView: UIView = {
        let view = UIView()
        view.layer.contents = ZHHUtilities.imageNamed("img_player_shadow_top")?.cgImage
        return view
    }()

    /// 底部工具栏
    private let bottomToolView: UIView = {
        let view = UIView()
        view.layer.contents = ZHHUtilities.imageNamed("img_player_shadow_bottom")?.cgImage
        return view
    }()

    /// 标题
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 15)
        return label
    }()

    /// 播放 / 暂停
    private let playOrPauseButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(ZHHUtilities.imageNamed("ic_player_play"), for: .normal)
        button.setImage(ZHHUtilities.imageNamed("ic_player_pause"), for: .selected)
        return button
    }()

    /// 当前时间
    private let currentTimeLabel: UILabel = CustomControlView.makeTimeLabel(alignment: .center)

    /// 总时间
    private let totalTimeLabel: UILabel = CustomControlView.makeTimeLabel(alignment: .center)

    /// 进度条
    private lazy var slider: ZHHSliderView = {
        let slider = ZHHSliderView()
        slider.delegate = self
        slider.maximumTrackTintColor = UIColor.lightGray.withAlphaComponent(0.8)
        slider.bufferTrackTintColor = UIColor.white.withAlphaComponent(0.5)
        slider.minimumTrackTintColor = .white
        slider.setThumbImage(ZHHUtilities.imageNamed("ic_player_slider"), for: .normal)
        slider.sliderHeight = 2
        return slider
    }()

    /// 全屏按钮
    private let fullScreenButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(ZHHUtilities.imageNamed("ic_player_fullscreen"), for: .normal)
        return button
    }()

    /// 工具栏隐藏后显示在最底部的细进度条
    private let bottomProgress: ZHHSliderView = {
        let slider = ZHHSliderView()
        slider.maximumTrackTintColor = .clear
        slider.bufferTrackTintColor = .clear
        slider.minimumTrackTintColor = .white
        slider.sliderHeight = 1
        slider.isHideSliderBlock = true
        return slider
    }()

    /// 加载圈
    private let activity = ZHHLoadingView()

    /// 封面槽位（首帧前遮住黑屏）；由外部 Kingfisher 设图
    private(set) lazy var coverImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    /// 工具栏当前是否处于显示状态
    private var isShow = false

    /// 控制层是否出现（用于转屏前后保持状态）
    private var controlViewAppeared = false

    /// 延时隐藏任务
    private var afterBlock: DispatchWorkItem?

    // MARK: - 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        setupGestures()
        resetControlView()
        clipsToBounds = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        cancelObservation?()
        cancelAutoFadeOutControlView()
    }

    // MARK: - 布局

    override func layoutSubviews() {
        super.layoutSubviews()
        let viewWidth = bounds.width
        let viewHeight = bounds.height
        let margin: CGFloat = 9
        let hasSafeInset = safeAreaInsets.bottom > 0 && isFullscreenDisplay

        coverImageView.frame = bounds

        // 加载圈：略偏下，避开中央播放按钮
        activity.frame = CGRect(x: 0, y: 0, width: 80, height: 80)
        activity.center = CGPoint(x: bounds.midX, y: bounds.midY + 10)

        // 顶部栏与标题
        topToolView.frame = CGRect(x: 0, y: 0, width: viewWidth, height: hasSafeInset ? 80 : 40)
        let titleX: CGFloat = isFullscreenDisplay ? 40 : 15
        titleLabel.frame = CGRect(x: titleX, y: 0, width: viewWidth - titleX - 15, height: 30)
        titleLabel.center.y = topToolView.bounds.midY

        // 底部栏
        let bottomHeight: CGFloat = hasSafeInset ? 100 : 40
        bottomToolView.frame = CGRect(x: 0, y: viewHeight - bottomHeight, width: viewWidth, height: bottomHeight)
        playOrPauseButton.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        playOrPauseButton.center = CGPoint(x: bounds.midX, y: bounds.midY)

        // 底部栏内部：当前时间 -> 滑杆 -> 总时间 -> 全屏按钮
        let sideInset: CGFloat = hasSafeInset ? 44 : 0
        currentTimeLabel.frame = CGRect(x: sideInset + 15 - (hasSafeInset ? 15 : 0), y: (bottomHeight - 28) / 2, width: 62, height: 28)
        fullScreenButton.frame = CGRect(x: viewWidth - 28 - (hasSafeInset ? 44 : margin), y: 0, width: 28, height: 28)
        fullScreenButton.center.y = currentTimeLabel.center.y
        totalTimeLabel.frame = CGRect(x: fullScreenButton.frame.minX - 62 - 4, y: 0, width: 62, height: 28)
        totalTimeLabel.center.y = currentTimeLabel.center.y
        let sliderX = currentTimeLabel.frame.maxX + 4
        slider.frame = CGRect(x: sliderX, y: 0, width: totalTimeLabel.frame.minX - sliderX - 4, height: 30)
        slider.center.y = currentTimeLabel.center.y

        // 工具栏收起时的细进度条
        bottomProgress.frame = CGRect(x: 0, y: viewHeight - 1, width: viewWidth, height: 1)

        // 按当前显示状态摆放工具栏
        if isShow {
            topToolView.frame.origin.y = 0
            bottomToolView.frame.origin.y = viewHeight - bottomToolView.frame.height
            playOrPauseButton.alpha = 1
        } else {
            topToolView.frame.origin.y = -topToolView.frame.height
            bottomToolView.frame.origin.y = viewHeight
            playOrPauseButton.alpha = 0
        }
    }

    // MARK: - 对外方法

    /// 绑定会话并订阅进度 / 状态
    func bind(session: PlayerSession) {
        cancelObservation?()
        self.session = session
        cancelObservation = session.observe { [weak self] event in
            self?.handle(event)
        }
    }

    /// 设置标题；封面请对 `coverImageView` 自行设图
    func setTitle(_ title: String?) {
        resetControlView()
        layoutIfNeeded()
        titleLabel.text = title
        coverImageView.isHidden = false
        showControlView(animated: true)
    }

    /// 同步全屏态（影响安全区布局）
    func updateFullscreenMode(_ isFullscreen: Bool) {
        isFullscreenDisplay = isFullscreen
        setNeedsLayout()
        if controlViewAppeared {
            showControlView(animated: false)
        } else {
            hideControlView(animated: false)
        }
    }

    /// 重置控制层
    func resetControlView() {
        bottomToolView.alpha = 1
        slider.value = 0
        slider.bufferValue = 0
        currentTimeLabel.text = "00:00"
        totalTimeLabel.text = "00:00"
        backgroundColor = .clear
        playOrPauseButton.isSelected = true
        titleLabel.text = ""
    }
}

// MARK: - 布局搭建

private extension CustomControlView {

    /// 添加子视图并绑定事件
    func setupUI() {
        addSubview(coverImageView)
        addSubview(topToolView)
        addSubview(bottomToolView)
        addSubview(playOrPauseButton)
        topToolView.addSubview(titleLabel)
        bottomToolView.addSubview(currentTimeLabel)
        bottomToolView.addSubview(slider)
        bottomToolView.addSubview(totalTimeLabel)
        bottomToolView.addSubview(fullScreenButton)
        addSubview(bottomProgress)
        addSubview(activity)

        playOrPauseButton.addTarget(self, action: #selector(playPauseButtonClick), for: .touchUpInside)
        fullScreenButton.addTarget(self, action: #selector(fullScreenButtonClick), for: .touchUpInside)
    }

    /// 安装单击 / 双击 / 捏合；禁用拖动手势
    func setupGestures() {
        gestureControl.disableTypes = [.pan, .longPress]
        gestureControl.disablePanMovingDirection = .all
        gestureControl.triggerCondition = { [weak self] _, _, _, touch in
            guard let self else { return false }
            let sliderRect = self.bottomToolView.convert(self.slider.frame, to: self)
            return !sliderRect.contains(touch.location(in: self))
        }
        gestureControl.singleTapped = { [weak self] _ in self?.handleSingleTap() }
        gestureControl.doubleTapped = { [weak self] _ in self?.playOrPause() }
        gestureControl.pinched = { [weak self] _, scale in
            self?.session?.scalingMode = scale > 1 ? .aspectFill : .aspectFit
        }
        gestureControl.addGesture(to: self)
    }

    /// 创建时间文案
    static func makeTimeLabel(alignment: NSTextAlignment) -> UILabel {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 14)
        label.textAlignment = alignment
        return label
    }
}

// MARK: - 交互与工具栏动画

private extension CustomControlView {

    /// 播放暂停按钮
    @objc func playPauseButtonClick() {
        playOrPause()
    }

    /// 全屏按钮
    @objc func fullScreenButtonClick() {
        onFullscreenTap?()
    }

    /// 根据当前选中状态取反并执行播放 / 暂停
    func playOrPause() {
        playOrPauseButton.isSelected.toggle()
        if playOrPauseButton.isSelected {
            session?.play()
        } else {
            session?.pause()
        }
    }

    /// 单击：切换工具栏显隐
    func handleSingleTap() {
        if controlViewAppeared {
            hideControlView(animated: true)
        } else {
            hideControlView(animated: false)
            showControlView(animated: true)
        }
    }

    /// 无动画地摆出工具栏
    func showControlView() {
        topToolView.alpha = 1
        bottomToolView.alpha = 1
        isShow = true
        topToolView.frame.origin.y = 0
        bottomToolView.frame.origin.y = bounds.height - bottomToolView.frame.height
        playOrPauseButton.alpha = 1
    }

    /// 无动画地收起工具栏
    func hideControlView() {
        isShow = false
        topToolView.frame.origin.y = -topToolView.frame.height
        bottomToolView.frame.origin.y = bounds.height
        playOrPauseButton.alpha = 0
        topToolView.alpha = 0
        bottomToolView.alpha = 0
    }

    /// 延时自动隐藏
    func autoFadeOutControlView() {
        controlViewAppeared = true
        cancelAutoFadeOutControlView()
        let item = DispatchWorkItem { [weak self] in self?.hideControlView(animated: true) }
        afterBlock = item
        DispatchQueue.main.asyncAfter(deadline: .now() + autoHiddenTimeInterval, execute: item)
    }

    /// 取消延时隐藏
    func cancelAutoFadeOutControlView() {
        afterBlock?.cancel()
        afterBlock = nil
    }

    /// 隐藏工具栏（可动画）
    func hideControlView(animated: Bool) {
        controlViewAppeared = false
        UIView.animate(withDuration: animated ? autoFadeTimeInterval : 0) {
            self.hideControlView()
        } completion: { _ in
            self.bottomProgress.isHidden = false
        }
    }

    /// 显示工具栏（可动画），同时开启自动隐藏计时
    func showControlView(animated: Bool) {
        controlViewAppeared = true
        autoFadeOutControlView()
        UIView.animate(withDuration: animated ? autoFadeTimeInterval : 0) {
            self.showControlView()
        } completion: { _ in
            self.bottomProgress.isHidden = true
        }
    }

    /// 处理会话事件
    func handle(_ event: PlayerEvent) {
        switch event {
        case let .stateChanged(state):
            update(for: state)
        case let .timeUpdated(current, duration):
            if !slider.isdragging {
                currentTimeLabel.text = ZHHUtilities.convertTimeSecond(Int(current))
                totalTimeLabel.text = ZHHUtilities.convertTimeSecond(Int(duration))
                let progress = duration > 0 ? Float(current / duration) : 0
                slider.value = progress
                bottomProgress.value = progress
            }
        case let .buffered(time):
            let duration = session?.duration ?? 0
            let buffer = duration > 0 ? Float(min(time / duration, 1)) : 0
            slider.bufferValue = buffer
            bottomProgress.bufferValue = buffer
        default:
            break
        }
    }

    /// 按会话状态刷新播放按钮 / 加载圈 / 封面
    func update(for state: PlayerState) {
        switch state {
        case .loading:
            coverImageView.isHidden = false
            activity.startAnimating()
        case .ready:
            coverImageView.isHidden = true
            activity.stopAnimating()
        case .playing:
            playOrPauseButton.isSelected = true
            coverImageView.isHidden = true
            activity.stopAnimating()
        case .buffering:
            playOrPauseButton.isSelected = true
            activity.startAnimating()
        case .paused:
            playOrPauseButton.isSelected = false
            activity.stopAnimating()
        case .failed, .ended:
            activity.stopAnimating()
        case .idle:
            break
        }
    }
}

// MARK: - ZHHSliderViewDelegate

extension CustomControlView: ZHHSliderViewDelegate {

    func sliderTouchBegan(_ value: Float) {
        slider.isdragging = true
    }

    func sliderTouchEnded(_ value: Float) {
        guard let session, session.duration > 0 else {
            slider.isdragging = false
            return
        }
        session.seek(to: session.duration * Double(value)) { [weak self] result in
            if case .success = result { self?.slider.isdragging = false }
        }
    }

    func sliderValueDidChange(_ value: Float) {
        guard let session, session.duration > 0 else {
            slider.value = 0
            return
        }
        slider.isdragging = true
        currentTimeLabel.text = ZHHUtilities.convertTimeSecond(Int(session.duration * Double(value)))
    }

    func sliderTapped(_ value: Float) {
        guard let session, session.duration > 0 else {
            slider.isdragging = false
            slider.value = 0
            return
        }
        slider.isdragging = true
        session.seek(to: session.duration * Double(value)) { [weak self] result in
            guard case .success = result else { return }
            self?.slider.isdragging = false
            session.play()
        }
    }
}
