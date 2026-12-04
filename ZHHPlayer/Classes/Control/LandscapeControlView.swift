//
//  LandscapeControlView.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  横屏全屏控制壳：返回 / 锁 / 状态栏 / 底栏进度；不直接订阅 Session。
//

import UIKit

/// 横屏全屏控制壳。
///
/// 职责：横屏布局、锁屏显隐与安全区适配；事件上抛给 `PlayerControlView`。
/// 用法：由总壳创建并转发状态；不要在此订阅 `PlayerSession`。
///
/// 层级：顶底阴影与 `contentView` 同级；控件只进容器内的 `topToolView` / `bottomToolView` / 锁。
/// 布局：`contentView` 左右内收；顶底渐变同高、工具条高度另定；阴影铺满本壳宽度。
@MainActor
public final class LandscapeControlView: UIView {
    // MARK: - 回调

    /// 播放 / 暂停。
    public var onPlayPauseTap: (() -> Void)?
    /// 退出全屏。
    public var onBackTap: (() -> Void)?
    /// 锁屏切换；参数为切换后是否锁定。
    public var onLockTap: ((Bool) -> Void)?
    /// 点击倍速；由总壳切换 `session.rate`。
    public var onRateTap: (() -> Void)?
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
    /// 是否显示自定义状态栏。
    public var showsCustomStatusBar = true {
        didSet {
            statusBarView.isHidden = !showsCustomStatusBar
            setNeedsLayout()
        }
    }
    /// 加载中是否隐藏播停按钮。
    public var hidesPlayButtonForLoading = false {
        didSet { updatePlayOrPauseVisibility() }
    }
    /// 当前画面缩放；仅 `aspectFit` 时按片源比例内收 contentView。
    public var scalingMode: PlayerScalingMode = .aspectFit {
        didSet { guard oldValue != scalingMode else { return }; setNeedsLayout() }
    }
    /// 片源展示尺寸；用于计算 aspectFit 黑边。默认 16:9。
    public var videoPresentationSize: CGSize = CGSize(width: 16, height: 9) {
        didSet {
            guard videoPresentationSize.width > 0, videoPresentationSize.height > 0 else { return }
            guard oldValue != videoPresentationSize else { return }
            setNeedsLayout()
        }
    }

    // MARK: - 状态

    /// 控制栏是否可见。
    public private(set) var isControlVisible = true
    /// 是否锁屏。
    public private(set) var isLockedScreen = false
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

    /// 顶部阴影（装饰；与 contentView 同级，不承载控件）。
    private lazy var topShadowView: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.layer.contents = ZHHUtilities.imageNamed("img_player_shadow_top")?.cgImage
        return view
    }()
    /// 底部阴影（装饰；与 contentView 同级，不承载控件）。
    private lazy var bottomShadowView: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.layer.contents = ZHHUtilities.imageNamed("img_player_shadow_bottom")?.cgImage
        return view
    }()

    /// 控件总容器：按安全区 inset；顶栏 / 底栏 / 锁贴边排布，与阴影同级。
    private lazy var contentView: UIView = {
        let view = UIView()
        view.backgroundColor = .clear
        return view
    }()

    /// 顶栏：状态栏 / 返回 / 标题（无阴影）。
    private lazy var topToolView = UIView()
    /// 底栏：播停 / 时间 / 滑杆（无阴影）。
    private lazy var bottomToolView = UIView()

    /// 自定义状态栏。
    private lazy var statusBarView: ZHHPlayerStatusBar = {
        let view = ZHHPlayerStatusBar()
        view.isHidden = !showsCustomStatusBar
        return view
    }()
    /// 返回。
    private lazy var backButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(ZHHUtilities.imageNamed("ic_player_back"), for: .normal)
        button.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        return button
    }()
    /// 标题。
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 15)
        return label
    }()

    /// 底栏播停。
    private lazy var playOrPauseButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(ZHHUtilities.imageNamed("ic_player_play"), for: .normal)
        button.setImage(ZHHUtilities.imageNamed("ic_player_pause"), for: .selected)
        button.addTarget(self, action: #selector(playPauseTapped), for: .touchUpInside)
        return button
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
        return slider
    }()

    /// 锁屏（与顶底栏同属 contentView）。
    private lazy var lockButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(ZHHUtilities.imageNamed("ic_player_unlock"), for: .normal)
        button.setImage(ZHHUtilities.imageNamed("ic_player_lock"), for: .selected)
        button.addTarget(self, action: #selector(lockTapped), for: .touchUpInside)
        return button
    }()
    /// 倍速（顶栏右侧）。
    private lazy var rateButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setTitle("1.0x", for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        button.addTarget(self, action: #selector(rateTapped), for: .touchUpInside)
        return button
    }()

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func layoutSubviews() {
        super.layoutSubviews()
        layoutToolViews()
    }

    public override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    // MARK: - 公开 API

    /// 设置标题。
    public func setTitle(_ title: String?) { titleLabel.text = title }

    /// 当前标题文案。
    public var titleText: String? { titleLabel.text }

    /// 同步播停选中态。
    public func updatePlaying(_ isPlaying: Bool) { playOrPauseButton.isSelected = isPlaying }

    /// 同步倍速按钮文案。
    public func updateRate(_ rate: Float) {
        let text: String
        if abs(rate - rate.rounded()) < 0.01 {
            text = String(format: "%.1fx", rate)
        } else {
            text = String(format: "%.2fx", rate)
        }
        rateButton.setTitle(text, for: .normal)
    }

    /// 刷新进度与时间文案。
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

    /// 同步锁屏态（UI）；手势禁用由总壳处理。
    public func updateLockedScreen(_ locked: Bool) {
        // 状态
        isLockedScreen = locked
        lockButton.isSelected = locked

        // 锁屏只留锁按钮；解锁且控制栏可见时恢复顶底栏与阴影
        if locked {
            updateTopBottomAlpha(0)
            playOrPauseButton.alpha = 0
        } else if isControlVisible {
            updateTopBottomAlpha(1)
            updatePlayOrPauseVisibility()
        }

        // 显隐位移落在 layoutToolViews
        setNeedsLayout()
    }

    /// 进入 / 离开横屏展示时启停状态栏计时。
    public func updateActive(_ active: Bool) {
        if active {
            statusBarView.startTimer()
        } else {
            // 离开横屏时停表并解除锁屏，避免回到竖屏仍锁着
            statusBarView.destroyTimer()
            updateLockedScreen(false)
        }
    }

    /// 复位。
    public func reset() {
        // 进度与时间
        slider.value = 0
        slider.bufferValue = 0
        currentTimeLabel.text = "00:00"
        totalTimeLabel.text = "00:00"

        // 播停与锁屏
        playOrPauseButton.isSelected = true
        updateLockedScreen(false)
    }

    /// 显示控制栏；锁屏时仍露出锁按钮。
    public func showControlView(animated: Bool) {
        // 可见态
        isControlVisible = true
        lockButton.isUserInteractionEnabled = true
        let duration = animated ? autoFadeTimeInterval : 0

        // 动画体：锁屏只露锁；未锁则顶底栏归位；锁按钮 fade 显示
        let animations = { [weak self] in
            guard let self else { return }

            // 顶底栏 + 阴影：锁屏藏起，未锁归位
            if self.isLockedScreen {
                self.updateTopBottomAlpha(0)
                self.playOrPauseButton.alpha = 0
            } else {
                self.updateTopBottomAlpha(1)
                self.updateTopBarY(0)
                self.updateBottomBarY(self.contentView.zhh_height - self.bottomToolView.zhh_height)
                self.updatePlayOrPauseVisibility()
            }

            // 锁按钮 fade 显示
            self.lockButton.alpha = 1
        }

        // 无动画直接套；有动画走缓出
        if duration <= 0 {
            animations()
        } else {
            UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: animations)
        }
    }

    /// 隐藏控制栏；锁按钮 fade 隐藏。
    public func hideControlView(animated: Bool) {
        // 隐藏态
        isControlVisible = false
        let duration = animated ? autoFadeTimeInterval : 0

        // 顶底滑出并淡出；锁按钮原地淡出
        let animations = { [weak self] in
            guard let self else { return }
            self.updateTopBottomAlpha(0)
            self.updateTopBarY(-self.topToolView.zhh_height)
            self.updateBottomBarY(self.contentView.zhh_height)
            self.lockButton.alpha = 0
            self.playOrPauseButton.alpha = 0
        }

        // 淡出结束后关掉点击，避免透明态误触
        let finish = { [weak self] in
            self?.lockButton.isUserInteractionEnabled = false
        }

        // 无动画直接套；有动画走缓入，完成后再 finish
        if duration <= 0 {
            animations()
            finish()
        } else {
            UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseIn, .beginFromCurrentState], animations: animations) { _ in
                finish()
            }
        }
    }

    /// 滑杆在指定坐标系下的 frame。
    public func sliderFrame(in view: UIView) -> CGRect {
        slider.convert(slider.bounds, to: view)
    }

    /// 锁按钮在指定坐标系下的 frame，供手势命中过滤。
    public func lockButtonFrame(in view: UIView) -> CGRect {
        lockButton.convert(lockButton.bounds, to: view)
    }
}

// MARK: - 布局

private extension LandscapeControlView {
    /// 组装层级：阴影与 contentView 同级；控件只进容器内顶底栏与锁。
    func setupUI() {
        backgroundColor = .clear

        // 同级：阴影在下，控件容器在上
        [topShadowView, bottomShadowView, contentView].forEach(addSubview)

        // 容器内：顶栏 / 底栏 / 锁
        [topToolView, bottomToolView, lockButton].forEach(contentView.addSubview)

        // 顶栏：状态栏 / 返回 / 标题 / 倍速
        [statusBarView, backButton, titleLabel, rateButton].forEach(topToolView.addSubview)

        // 底栏：播停 / 时间 / 滑杆
        [playOrPauseButton, currentTimeLabel, slider, totalTimeLabel].forEach(bottomToolView.addSubview)
    }

    /// 底栏时间文案样式。
    func makeTimeLabel() -> UILabel {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 14)
        label.textAlignment = .center
        return label
    }

    /// 合并 window 兜底后的安全区。
    func resolvedSafeAreaInsets() -> UIEdgeInsets {
        let insets = ZHHUtilities.safeAreaInsets(for: self)
        let windowInsets = window?.safeAreaInsets ?? .zero
        return UIEdgeInsets(
            top: max(insets.top, windowInsets.top),
            left: max(insets.left, windowInsets.left),
            bottom: max(insets.bottom, windowInsets.bottom),
            right: max(insets.right, windowInsets.right)
        )
    }

    /// contentView 边距：左右取安全区与 aspectFit 黑边较大值；上下只跟画面黑边。
    /// Home 指示条不缩 contentView 高度，改由底栏高度消化，避免底部空一截。
    func resolvedContentInsets() -> UIEdgeInsets {
        let safe = resolvedSafeAreaInsets()
        let letterbox = scalingMode == .aspectFit
            ? aspectFitLetterboxInsets(containerSize: bounds.size, videoSize: videoPresentationSize)
            : .zero
        return UIEdgeInsets(
            top: letterbox.top,
            left: max(safe.left, letterbox.left),
            bottom: letterbox.bottom,
            right: max(safe.right, letterbox.right)
        )
    }

    /// 按容器与片源比例计算 aspectFit 四周黑边宽度。
    func aspectFitLetterboxInsets(containerSize: CGSize, videoSize: CGSize) -> UIEdgeInsets {
        guard containerSize.width > 0, containerSize.height > 0, videoSize.width > 0, videoSize.height > 0 else { return .zero }
        let containerAspect = containerSize.width / containerSize.height
        let videoAspect = videoSize.width / videoSize.height
        if containerAspect > videoAspect {
            // 左右黑边
            let contentWidth = containerSize.height * videoAspect
            let inset = max(0, (containerSize.width - contentWidth) * 0.5)
            return UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)
        }
        if containerAspect < videoAspect {
            // 上下黑边
            let contentHeight = containerSize.width / videoAspect
            let inset = max(0, (containerSize.height - contentHeight) * 0.5)
            return UIEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
        }
        return .zero
    }

    /// 横屏 frame：contentView 左右内收后内部贴边；阴影全宽并对齐顶底栏。
    func layoutToolViews() {
        let safe = resolvedSafeAreaInsets()
        let insets = resolvedContentInsets()
        contentView.frame = bounds.inset(by: insets)

        // 顶底渐变同高；工具条高度按内容单独定
        let width = contentView.bounds.width
        let height = contentView.bounds.height
        let shadowHeight: CGFloat = 120
        let topToolHeight: CGFloat = 80
        let bottomToolHeight = max(73, 48 + safe.bottom)
        let toolInset: CGFloat = 10
        let toolSize: CGFloat = 40
        let barsExpanded = isControlVisible && !isLockedScreen

        // 顶阴影全宽；顶栏相对 contentView
        let topToolY: CGFloat = barsExpanded ? 0 : -topToolHeight
        let topShadowY = barsExpanded ? contentView.frame.minY : contentView.frame.minY - shadowHeight
        topShadowView.frame = CGRect(x: 0, y: topShadowY, width: bounds.width, height: shadowHeight)
        topToolView.frame = CGRect(x: 0, y: topToolY, width: width, height: topToolHeight)
        statusBarView.frame = CGRect(x: 0, y: 0, width: width, height: 20)
        // 状态栏内边距：控件 x=10 + 40 热区内图标约再空 10，与返回视觉对齐
        statusBarView.contentInsets = UIEdgeInsets(top: 0, left: toolInset + 10, bottom: 0, right: toolInset + 10)
        let backY: CGFloat = showsCustomStatusBar ? statusBarView.zhh_bottom : 12
        backButton.frame = CGRect(x: toolInset, y: backY, width: toolSize, height: toolSize)
        rateButton.frame = CGRect(x: width - 52 - toolInset, y: backY, width: 52, height: toolSize)
        let titleX = backButton.zhh_right
        titleLabel.frame = CGRect(x: titleX, y: 0, width: max(0, rateButton.zhh_left - titleX - 4), height: 30)
        titleLabel.zhh_centerY = backButton.zhh_centerY

        // 底阴影全宽；底栏相对 contentView
        let bottomToolY: CGFloat = barsExpanded ? height - bottomToolHeight : height
        let bottomShadowY = barsExpanded ? contentView.frame.maxY - shadowHeight : contentView.frame.maxY
        bottomShadowView.frame = CGRect(x: 0, y: bottomShadowY, width: bounds.width, height: shadowHeight)
        bottomToolView.frame = CGRect(x: 0, y: bottomToolY, width: width, height: bottomToolHeight)

        // 底栏：播停与返回同为 40，左右 inset 10；纵向避开 Home 条
        let controlCenterY = bottomToolHeight - max(safe.bottom, 12) - 15
        playOrPauseButton.frame = CGRect(x: toolInset, y: 0, width: toolSize, height: toolSize)
        playOrPauseButton.zhh_centerY = controlCenterY
        updatePlayOrPauseVisibility()
        currentTimeLabel.frame = CGRect(x: playOrPauseButton.zhh_right + 4, y: 0, width: 62, height: 30)
        currentTimeLabel.zhh_centerY = controlCenterY
        totalTimeLabel.frame = CGRect(x: width - 62 - toolInset, y: 0, width: 62, height: 30)
        totalTimeLabel.zhh_centerY = controlCenterY
        let sliderX = currentTimeLabel.zhh_right + 4
        slider.frame = CGRect(x: sliderX, y: 0, width: max(0, totalTimeLabel.zhh_left - sliderX - 4), height: 30)
        slider.zhh_centerY = controlCenterY

        // 锁与返回同一 x / 尺寸；显隐由 alpha fade（layout 不改 alpha，避免打断动画）
        lockButton.frame = CGRect(x: toolInset, y: 0, width: toolSize, height: toolSize)
        lockButton.zhh_centerY = height * 0.5
    }

    /// 顶栏相对 contentView 位移；顶阴影按自身高度进出。
    func updateTopBarY(_ y: CGFloat) {
        topToolView.zhh_y = y
        let shadowHeight = topShadowView.zhh_height
        let shadowY = y < 0 ? contentView.frame.minY - shadowHeight : contentView.frame.minY
        topShadowView.frame = CGRect(x: 0, y: shadowY, width: bounds.width, height: shadowHeight)
    }

    /// 底栏相对 contentView 位移；底阴影按自身高度进出。
    func updateBottomBarY(_ y: CGFloat) {
        bottomToolView.zhh_y = y
        let shadowHeight = bottomShadowView.zhh_height
        let visible = y + bottomToolView.zhh_height <= contentView.zhh_height + 0.5
        let shadowY = visible ? contentView.frame.maxY - shadowHeight : contentView.frame.maxY
        bottomShadowView.frame = CGRect(x: 0, y: shadowY, width: bounds.width, height: shadowHeight)
    }

    /// 顶底工具条与阴影同步透明度。
    func updateTopBottomAlpha(_ alpha: CGFloat) {
        topShadowView.alpha = alpha
        bottomShadowView.alpha = alpha
        topToolView.alpha = alpha
        bottomToolView.alpha = alpha
    }

    /// 加载中、隐藏栏或锁屏时不显示播停。
    func updatePlayOrPauseVisibility() {
        playOrPauseButton.alpha = (!hidesPlayButtonForLoading && isControlVisible && !isLockedScreen) ? 1 : 0
    }

    @objc func playPauseTapped() { onPlayPauseTap?() }

    @objc func backTapped() { onBackTap?() }

    @objc func rateTapped() { onRateTap?() }

    @objc func lockTapped() {
        let locked = !lockButton.isSelected
        updateLockedScreen(locked)
        onLockTap?(locked)
    }
}

// MARK: - ZHHSliderViewDelegate

extension LandscapeControlView: @preconcurrency ZHHSliderViewDelegate {
    /// 滑杆按下，转发给总壳。
    public func sliderTouchBegan(_ value: Float) { onSliderTouchBegan?(value) }
    /// 滑杆拖动中，转发给总壳。
    public func sliderValueDidChange(_ value: Float) { onSliderValueChanged?(value) }
    /// 滑杆松手，转发给总壳。
    public func sliderTouchEnded(_ value: Float) { onSliderTouchEnded?(value) }
    /// 滑杆点击跳转，转发给总壳。
    public func sliderTapped(_ value: Float) { onSliderTapped?(value) }
}
