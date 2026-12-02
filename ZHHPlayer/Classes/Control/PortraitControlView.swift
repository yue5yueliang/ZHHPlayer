//
//  PortraitControlView.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  竖屏控制壳：标题 / 中心播停 / 底栏进度与全屏按钮；不直接订阅 Session。
//

import UIKit

/// 竖屏（非全屏）控制壳。
///
/// 职责：竖屏布局与控件显隐；点击 / 滑杆事件上抛给 `PlayerControlView`。
/// 用法：由总壳创建并转发状态；不要在此订阅 `PlayerSession`。
///
/// 层级：顶底阴影与 `contentView` 同级；控件只进 `topToolView` / `bottomToolView` / 中心播停（对齐横屏结构）。
/// 布局：系统 `NSLayoutAnchor`；显隐：`transform` 滑出，不改约束常量。
@MainActor
public final class PortraitControlView: UIView {
    // MARK: - 回调

    /// 播放 / 暂停。
    public var onPlayPauseTap: (() -> Void)?
    /// 进入全屏。
    public var onFullscreenTap: (() -> Void)?
    /// 滑杆按下。
    public var onSliderTouchBegan: ((Float) -> Void)?
    /// 滑杆拖动中。
    public var onSliderValueChanged: ((Float) -> Void)?
    /// 滑杆松手。
    public var onSliderTouchEnded: ((Float) -> Void)?
    /// 滑杆点击跳转。
    public var onSliderTapped: ((Float) -> Void)?

    // MARK: - 配置

    /// 显隐动画时长。
    public var autoFadeTimeInterval: TimeInterval = 0.25
    /// 加载中是否隐藏中心播停按钮。
    public var hidesPlayButtonForLoading = false {
        didSet { updatePlayOrPauseVisibility() }
    }

    // MARK: - 状态

    /// 控制栏是否可见。
    public private(set) var isControlVisible = true
    /// 滑杆是否在拖动。
    public var isDragging: Bool {
        get { slider.isdragging }
        set { slider.isdragging = newValue }
    }
    /// 当前滑杆进度。
    public var sliderValue: Float {
        get { slider.value }
        set { slider.value = newValue }
    }

    // MARK: - 子视图

    /// 顶部阴影（装饰；与 contentView 同级）。
    private lazy var topShadowView: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.layer.contents = ZHHUtilities.imageNamed("img_player_shadow_top")?.cgImage
        return view
    }()
    /// 底部阴影（装饰；与 contentView 同级）。
    private lazy var bottomShadowView: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.layer.contents = ZHHUtilities.imageNamed("img_player_shadow_bottom")?.cgImage
        return view
    }()

    /// 控件总容器：顶栏 / 底栏 / 中心播停。
    private lazy var contentView: UIView = {
        let view = UIView()
        view.backgroundColor = .clear
        return view
    }()

    /// 顶栏：标题（无阴影）。
    private lazy var topToolView = UIView()
    /// 底栏：时间 / 滑杆 / 全屏（无阴影）。
    private lazy var bottomToolView = UIView()

    /// 标题。
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 15)
        return label
    }()

    /// 中心播停。
    private lazy var playOrPauseButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(ZHHUtilities.imageNamed("ic_player_play_center"), for: .normal)
        button.setImage(ZHHUtilities.imageNamed("ic_player_pause_center"), for: .selected)
        button.addTarget(self, action: #selector(playPauseTapped), for: .touchUpInside)
        return button
    }()

    /// 底栏时间 / 滑杆 / 全屏横排。
    private lazy var bottomStackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [currentTimeLabel, slider, totalTimeLabel, fullScreenButton])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 4
        stack.distribution = .fill
        return stack
    }()
    /// 当前时间。
    private lazy var currentTimeLabel: UILabel = makeTimeLabel()
    /// 总时长。
    private lazy var totalTimeLabel: UILabel = makeTimeLabel()
    /// 进度滑杆。
    private lazy var slider: ZHHSliderView = {
        let slider = ZHHSliderView()
        slider.delegate = self
        slider.maximumTrackTintColor = UIColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 0.8)
        slider.bufferTrackTintColor = UIColor(red: 1, green: 1, blue: 1, alpha: 0.5)
        slider.minimumTrackTintColor = .white
        slider.setThumbImage(ZHHUtilities.imageNamed("ic_player_slider"), for: .normal)
        slider.sliderHeight = 2
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        slider.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return slider
    }()
    /// 全屏按钮。
    private lazy var fullScreenButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(ZHHUtilities.imageNamed("ic_player_fullscreen"), for: .normal)
        button.addTarget(self, action: #selector(fullscreenTapped), for: .touchUpInside)
        return button
    }()

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        setupConstraints()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func layoutSubviews() {
        super.layoutSubviews()
        updatePlayOrPauseVisibility()
        updateChromeTransforms()
    }

    // MARK: - 公开 API

    /// 设置标题。
    public func setTitle(_ title: String?) { titleLabel.text = title }

    /// 当前标题文案。
    public var titleText: String? { titleLabel.text }

    /// 同步播停选中态。
    public func updatePlaying(_ isPlaying: Bool) { playOrPauseButton.isSelected = isPlaying }

    /// 刷新进度与时间文案；拖动中由总壳决定是否跳过。
    public func updateProgress(value: Float, buffer: Float, currentTimeText: String, totalTimeText: String) {
        guard !slider.isdragging else { return }
        slider.value = value
        slider.bufferValue = buffer
        currentTimeLabel.text = currentTimeText
        totalTimeLabel.text = totalTimeText
    }

    /// 仅更新缓冲进度。
    public func updateBuffer(_ buffer: Float) { slider.bufferValue = buffer }

    /// 拖动预览时更新时间与滑杆。
    public func updateSeekPreview(value: Float, currentTimeText: String) {
        slider.isdragging = true
        slider.value = value
        currentTimeLabel.text = currentTimeText
    }

    /// 复位。
    public func reset() {
        // 进度与时间
        slider.value = 0
        slider.bufferValue = 0
        currentTimeLabel.text = "00:00"
        totalTimeLabel.text = "00:00"

        // 默认显示暂停图标（对齐起播前 selected）
        playOrPauseButton.isSelected = true
    }

    /// 显示控制栏。
    public func showControlView(animated: Bool) {
        // 可见态
        isControlVisible = true
        let duration = animated ? autoFadeTimeInterval : 0

        // 顶底栏 + 阴影 transform 归位；播停由约束居中，只更新 alpha
        let animations = { [weak self] in
            guard let self else { return }
            self.updateTopBottomAlpha(1)
            self.updateChromeTransforms()
            self.updatePlayOrPauseVisibility()
        }

        // 无动画直接归位，否则走 UIView 缓出
        if duration <= 0 {
            animations()
        } else {
            UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: animations)
        }
    }

    /// 隐藏控制栏。
    public func hideControlView(animated: Bool) {
        // 隐藏态
        isControlVisible = false
        let duration = animated ? autoFadeTimeInterval : 0

        // 顶底滑出同时淡出，避免生硬切帧
        let animations = { [weak self] in
            guard let self else { return }
            self.updateTopBottomAlpha(0)
            self.updateChromeTransforms()
            self.updatePlayOrPauseVisibility()
        }

        // 无动画直接滑出，否则走 UIView 缓入
        if duration <= 0 {
            animations()
        } else {
            UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseIn, .beginFromCurrentState], animations: animations)
        }
    }

    /// 滑杆在指定坐标系下的 frame，供手势命中与 seek 预览定位。
    public func sliderFrame(in view: UIView) -> CGRect {
        slider.convert(slider.bounds, to: view)
    }
}

// MARK: - 布局

private extension PortraitControlView {
    /// 组装层级：阴影与 contentView 同级；控件进顶底栏与中心播停。
    func setupUI() {
        backgroundColor = .clear

        // 同级：阴影在下，控件容器在上
        [topShadowView, bottomShadowView, contentView].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }

        // 容器内：顶栏 / 底栏 / 中心播停
        [topToolView, bottomToolView, playOrPauseButton].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview($0)
        }

        // 顶栏标题
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        topToolView.addSubview(titleLabel)

        // 底栏：时间 / 滑杆 / 全屏横排
        bottomStackView.translatesAutoresizingMaskIntoConstraints = false
        bottomToolView.addSubview(bottomStackView)
    }

    /// 系统约束：阴影贴边；contentView 铺满；显隐不改约束。
    func setupConstraints() {
        let toolInset: CGFloat = 10
        // 顶底渐变同高；工具条高度按内容单独定
        let shadowHeight: CGFloat = 80
        let toolHeight: CGFloat = 40
        // 外壳由父视图 frame 布局，宽为 0 时左右边距须让步，避免与 autoresizing width==0 冲突
        let edgePriority = UILayoutPriority(999)

        // 阴影与 contentView 铺满本壳
        NSLayoutConstraint.activate([
            topShadowView.topAnchor.constraint(equalTo: topAnchor),
            topShadowView.leadingAnchor.constraint(equalTo: leadingAnchor),
            topShadowView.trailingAnchor.constraint(equalTo: trailingAnchor),
            topShadowView.heightAnchor.constraint(equalToConstant: shadowHeight),
            bottomShadowView.bottomAnchor.constraint(equalTo: bottomAnchor),
            bottomShadowView.leadingAnchor.constraint(equalTo: leadingAnchor),
            bottomShadowView.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomShadowView.heightAnchor.constraint(equalToConstant: shadowHeight),
            contentView.topAnchor.constraint(equalTo: topAnchor),
            contentView.leadingAnchor.constraint(equalTo: leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        // 顶底栏 + 中心播停（相对 contentView）
        NSLayoutConstraint.activate([
            topToolView.topAnchor.constraint(equalTo: contentView.topAnchor),
            topToolView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            topToolView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            topToolView.heightAnchor.constraint(equalToConstant: toolHeight),
            bottomToolView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            bottomToolView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            bottomToolView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            bottomToolView.heightAnchor.constraint(equalToConstant: toolHeight),
            playOrPauseButton.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            playOrPauseButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            playOrPauseButton.widthAnchor.constraint(equalToConstant: 44),
            playOrPauseButton.heightAnchor.constraint(equalToConstant: 44)
        ])

        // 顶栏标题：左右 inset 降优先级，窄宽 / 零宽时可被打断
        let titleLeading = titleLabel.leadingAnchor.constraint(equalTo: topToolView.leadingAnchor, constant: toolInset)
        let titleTrailing = titleLabel.trailingAnchor.constraint(equalTo: topToolView.trailingAnchor, constant: -toolInset)
        titleLeading.priority = edgePriority
        titleTrailing.priority = edgePriority
        NSLayoutConstraint.activate([
            titleLeading,
            titleTrailing,
            titleLabel.topAnchor.constraint(equalTo: topToolView.topAnchor, constant: 5),
            titleLabel.heightAnchor.constraint(equalToConstant: 30)
        ])

        // 底栏横排：时间固定宽，滑杆吃剩余，全屏靠右
        let stackLeading = bottomStackView.leadingAnchor.constraint(equalTo: bottomToolView.leadingAnchor, constant: toolInset)
        let stackTrailing = bottomStackView.trailingAnchor.constraint(equalTo: bottomToolView.trailingAnchor, constant: -toolInset)
        stackLeading.priority = edgePriority
        stackTrailing.priority = edgePriority
        NSLayoutConstraint.activate([
            stackLeading,
            stackTrailing,
            bottomStackView.centerYAnchor.constraint(equalTo: bottomToolView.centerYAnchor),
            bottomStackView.heightAnchor.constraint(equalToConstant: 30),
            currentTimeLabel.widthAnchor.constraint(equalToConstant: 62),
            totalTimeLabel.widthAnchor.constraint(equalToConstant: 62),
            fullScreenButton.widthAnchor.constraint(equalToConstant: 28),
            fullScreenButton.heightAnchor.constraint(equalToConstant: 28),
            slider.heightAnchor.constraint(equalToConstant: 30)
        ])
    }

    /// 底栏时间文案样式。
    func makeTimeLabel() -> UILabel {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 14)
        label.textAlignment = .center
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    /// 按可见态同步顶底工具条与阴影位移（各自按自身高度滑出）；约束只描述展开态。
    func updateChromeTransforms() {
        if isControlVisible {
            topShadowView.transform = .identity
            topToolView.transform = .identity
            bottomShadowView.transform = .identity
            bottomToolView.transform = .identity
            return
        }
        topShadowView.transform = CGAffineTransform(translationX: 0, y: -topShadowView.bounds.height)
        topToolView.transform = CGAffineTransform(translationX: 0, y: -topToolView.bounds.height)
        bottomShadowView.transform = CGAffineTransform(translationX: 0, y: bottomShadowView.bounds.height)
        bottomToolView.transform = CGAffineTransform(translationX: 0, y: bottomToolView.bounds.height)
    }

    /// 顶底工具条与阴影同步透明度。
    func updateTopBottomAlpha(_ alpha: CGFloat) {
        topShadowView.alpha = alpha
        bottomShadowView.alpha = alpha
        topToolView.alpha = alpha
        bottomToolView.alpha = alpha
    }

    /// 加载中或栏已隐藏时不显示中心播停。
    func updatePlayOrPauseVisibility() {
        playOrPauseButton.alpha = (!hidesPlayButtonForLoading && isControlVisible) ? 1 : 0
    }

    @objc func playPauseTapped() { onPlayPauseTap?() }

    @objc func fullscreenTapped() { onFullscreenTap?() }
}

// MARK: - ZHHSliderViewDelegate

extension PortraitControlView: @preconcurrency ZHHSliderViewDelegate {
    /// 滑杆按下，转发给总壳。
    public func sliderTouchBegan(_ value: Float) { onSliderTouchBegan?(value) }
    /// 滑杆拖动中，转发给总壳。
    public func sliderValueDidChange(_ value: Float) { onSliderValueChanged?(value) }
    /// 滑杆松手，转发给总壳。
    public func sliderTouchEnded(_ value: Float) { onSliderTouchEnded?(value) }
    /// 滑杆点击跳转，转发给总壳。
    public func sliderTapped(_ value: Float) { onSliderTapped?(value) }
}
