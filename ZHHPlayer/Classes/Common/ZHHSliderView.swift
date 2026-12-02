//
//  ZHHSliderView.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  带缓冲轨与拖动拇指的进度滑杆，支持点击跳转与加载动画。
//
import UIKit

// MARK: - 常量

/// 滑块的默认大小
private let kSliderButtonWH: CGFloat = 19.0

/// 滑杆的默认高度
private let kProgressH: CGFloat = 1.0

/// 拖动滑块时缩放动画的时长
private let kAnimate: TimeInterval = 0.3

// MARK: - ZHHSliderViewDelegate

/// 滑杆事件代理，所有方法均有默认空实现（可选实现）。
public protocol ZHHSliderViewDelegate: AnyObject {
    /// 滑块开始拖动
    func sliderTouchBegan(_ value: Float)

    /// 滑块拖动中（原 ZFSliderViewDelegate 的 `sliderValueChanged:`，为避免与同名闭包属性冲突而改名）
    func sliderValueDidChange(_ value: Float)

    /// 滑块拖动结束
    func sliderTouchEnded(_ value: Float)

    /// 滑杆被点击
    func sliderTapped(_ value: Float)
}

public extension ZHHSliderViewDelegate {
    func sliderTouchBegan(_ value: Float) {}
    func sliderValueDidChange(_ value: Float) {}
    func sliderTouchEnded(_ value: Float) {}
    func sliderTapped(_ value: Float) {}
}

// MARK: - ZHHSliderButton

/// 滑块按钮：把点击响应范围向外扩大 20pt，便于手指拖动。
public class ZHHSliderButton: UIButton {
    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // 扩大点击区域：命中点落在外扩后的 bounds 内即响应
        bounds.insetBy(dx: -20, dy: -20).contains(point)
    }
}

// MARK: - ZHHSliderView

/// 通用进度滑杆积木（背景条 + 缓冲条 + 播放进度条 + 滑块 + 可选加载条）。
///
/// 职责：给默认长视频控制层等场景复用；**不是**短视频/抖音皮肤。
/// 场景化细进度与加载动画应由宿主控制层（Demo / 业务）自行实现。
/// 用法：设置颜色 / 高度 / 滑块图片后赋值 `value` 与 `bufferValue`，通过 `delegate` 接收拖动与点击事件。
public class ZHHSliderView: UIView {
    // MARK: - 属性

    /// 事件代理
    public weak var delegate: ZHHSliderViewDelegate?

    /// 滑块
    public private(set) lazy var sliderButton: ZHHSliderButton = {
        let button = ZHHSliderButton(type: .custom)
        // 关闭高亮时的图片变暗（该属性 iOS 15 起标记废弃但仍生效，这里用 KVC 避免编译警告）
        button.setValue(false, forKey: "adjustsImageWhenHighlighted")
        return button
    }()

    /// 默认滑杆的颜色
    public var maximumTrackTintColor: UIColor? {
        didSet { bgProgressView.backgroundColor = maximumTrackTintColor }
    }

    /// 滑杆进度颜色
    public var minimumTrackTintColor: UIColor? {
        didSet { sliderProgressView.backgroundColor = minimumTrackTintColor }
    }

    /// 缓存进度颜色
    public var bufferTrackTintColor: UIColor? {
        didSet { bufferProgressView.backgroundColor = bufferTrackTintColor }
    }

    /// loading 进度颜色
    public var loadingTintColor: UIColor? {
        didSet { loadingBarView.backgroundColor = loadingTintColor }
    }

    /// 默认滑杆的图片（设置后背景色会被清除）
    public var maximumTrackImage: UIImage? {
        didSet {
            bgProgressView.image = maximumTrackImage
            maximumTrackTintColor = .clear
        }
    }

    /// 滑杆进度的图片（设置后进度色会被清除）
    public var minimumTrackImage: UIImage? {
        didSet {
            sliderProgressView.image = minimumTrackImage
            minimumTrackTintColor = .clear
        }
    }

    /// 缓存进度的图片（设置后缓冲色会被清除）
    public var bufferTrackImage: UIImage? {
        didSet {
            bufferProgressView.image = bufferTrackImage
            bufferTrackTintColor = .clear
        }
    }

    /// 滑杆进度，0...1，NaN 会被忽略
    public var value: Float {
        get { storedValue }
        set {
            guard !newValue.isNaN else { return }
            storedValue = min(1.0, newValue)

            // 有滑块时进度条跟随滑块中心，隐藏滑块时直接按比例
            if sliderButton.isHidden {
                sliderProgressView.zhh_width = bgProgressView.zhh_width * CGFloat(storedValue)
            } else {
                sliderButton.zhh_centerX = bgProgressView.zhh_width * CGFloat(storedValue)
                sliderProgressView.zhh_width = sliderButton.zhh_centerX
            }
        }
    }

    /// 缓存进度，0...1，NaN 会被忽略
    public var bufferValue: Float {
        get { storedBufferValue }
        set {
            guard !newValue.isNaN else { return }
            storedBufferValue = min(1.0, newValue)
            bufferProgressView.zhh_width = bgProgressView.zhh_width * CGFloat(storedBufferValue)
        }
    }

    /// 是否允许点击跳转，默认 true
    public var allowTapped = true {
        didSet {
            guard let tapGesture = tapGesture else { return }
            if allowTapped {
                if tapGesture.view !== self { addGestureRecognizer(tapGesture) }
            } else {
                removeGestureRecognizer(tapGesture)
            }
        }
    }

    /// 拖动滑块时是否有缩放动画，默认 true
    public var animate = true

    /// 滑杆的高度，NaN 会被忽略
    public var sliderHeight: CGFloat {
        get { storedSliderHeight }
        set {
            guard !newValue.isNaN else { return }
            storedSliderHeight = newValue
            bgProgressView.zhh_height = newValue
            bufferProgressView.zhh_height = newValue
            sliderProgressView.zhh_height = newValue
        }
    }

    /// 滑杆的圆角，NaN 会被忽略
    public var sliderRadius: CGFloat {
        get { storedSliderRadius }
        set {
            guard !newValue.isNaN else { return }
            storedSliderRadius = newValue
            for view in [bgProgressView, bufferProgressView, sliderProgressView] {
                view.layer.cornerRadius = newValue
                view.layer.masksToBounds = true
            }
        }
    }

    /// 是否隐藏滑块，默认 false；隐藏后仍可点击 / 拖动跳转（底进度条等场景）
    public var isHideSliderBlock = false {
        didSet {
            sliderButton.isHidden = isHideSliderBlock
            guard isHideSliderBlock else { return }
            bgProgressView.zhh_left = 0
            bufferProgressView.zhh_left = 0
            sliderProgressView.zhh_left = 0
        }
    }

    /// 是否正在拖动
    public var isdragging = false

    /// 向前还是向后拖动
    public var isForward = false

    /// 滑块大小，默认 19x19
    public var thumbSize = CGSize(width: kSliderButtonWH, height: kSliderButtonWH)

    private var storedValue: Float = 0
    private var storedBufferValue: Float = 0
    private var storedSliderHeight: CGFloat = 0
    private var storedSliderRadius: CGFloat = 0

    /// 是否处于加载动画中
    private var isLoading = false

    /// 进度背景
    private lazy var bgProgressView = makeProgressImageView(color: .gray)

    /// 缓存进度
    private lazy var bufferProgressView = makeProgressImageView(color: .white)

    /// 滑动进度
    private lazy var sliderProgressView = makeProgressImageView(color: .red)

    /// 加载条
    private lazy var loadingBarView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.isHidden = true
        return view
    }()

    /// 点击手势
    private var tapGesture: UITapGestureRecognizer?

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        addSubViews()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        addSubViews()
    }

    // MARK: - 布局

    public override func layoutSubviews() {
        super.layoutSubviews()
        guard !value.isNaN, !bufferValue.isNaN else { return }

        let viewWidth = bounds.size.width
        let viewHeight = bounds.size.height

        // 背景条：铺满宽度
        bgProgressView.frame = CGRect(x: 0, y: 0, width: viewWidth, height: sliderHeight)

        // 滑块：中心点随进度移动
        sliderButton.frame = CGRect(x: 0, y: 0, width: thumbSize.width, height: thumbSize.height)
        sliderButton.zhh_centerX = bgProgressView.zhh_width * CGFloat(value)

        // 进度条：有滑块时止于滑块中心，否则按比例
        let progressWidth = sliderButton.isHidden ? bgProgressView.zhh_width * CGFloat(value) : sliderButton.zhh_centerX
        sliderProgressView.frame = CGRect(x: 0, y: 0, width: progressWidth, height: sliderHeight)

        // 缓冲条
        bufferProgressView.frame = CGRect(x: 0, y: 0, width: bgProgressView.zhh_width * CGFloat(bufferValue), height: sliderHeight)

        // 加载条：初始极窄居中；加载动画进行中不改 frame，避免打断 CAAnimation
        if !isLoading {
            let loadingWidth: CGFloat = 0.1
            loadingBarView.frame = CGRect(x: (viewWidth - loadingWidth) / 2, y: (viewHeight - sliderHeight) / 2, width: loadingWidth, height: sliderHeight)
        }

        // 全部垂直居中
        bgProgressView.zhh_centerY = viewHeight * 0.5
        bufferProgressView.zhh_centerY = viewHeight * 0.5
        sliderProgressView.zhh_centerY = viewHeight * 0.5
        sliderButton.zhh_centerY = viewHeight * 0.5
    }
}

// MARK: - 对外方法

public extension ZHHSliderView {
    /// 开始加载动画：隐藏进度相关视图，显示并循环放大渐隐的加载条
    func startAnimating() {
        guard !isLoading else { return }
        isLoading = true
        bufferProgressView.isHidden = true
        sliderProgressView.isHidden = true
        sliderButton.isHidden = true
        loadingBarView.isHidden = false
        loadingBarView.alpha = 1
        loadingBarView.layer.removeAllAnimations()

        let animationGroup = CAAnimationGroup()
        animationGroup.duration = 0.4
        animationGroup.beginTime = CACurrentMediaTime() + 0.4
        animationGroup.repeatCount = .greatestFiniteMagnitude
        animationGroup.timingFunction = CAMediaTimingFunction(name: .linear)

        let scaleAnimation = CABasicAnimation()
        scaleAnimation.keyPath = "transform.scale.x"
        scaleAnimation.fromValue = 1000.0
        scaleAnimation.toValue = max(zhh_width * 10, 1000)

        let alphaAnimation = CABasicAnimation()
        alphaAnimation.keyPath = "opacity"
        alphaAnimation.fromValue = 1.0
        alphaAnimation.toValue = 0.0

        animationGroup.animations = [scaleAnimation, alphaAnimation]
        loadingBarView.layer.add(animationGroup, forKey: "loading")
    }

    /// 停止加载动画：恢复进度相关视图，隐藏加载条
    func stopAnimating() {
        isLoading = false
        bufferProgressView.isHidden = false
        sliderProgressView.isHidden = false
        sliderButton.isHidden = isHideSliderBlock
        loadingBarView.layer.removeAllAnimations()
        loadingBarView.transform = .identity
        loadingBarView.alpha = 1
        loadingBarView.isHidden = true
    }

    /// 设置滑块背景图
    func setBackgroundImage(_ image: UIImage?, for state: UIControl.State) {
        sliderButton.setBackgroundImage(image, for: state)
    }

    /// 设置滑块图片
    func setThumbImage(_ image: UIImage?, for state: UIControl.State) {
        sliderButton.setImage(image, for: state)
    }
}

// MARK: - 搭建

private extension ZHHSliderView {
    /// 创建填充式进度条视图（背景 / 缓冲 / 进度共用）
    func makeProgressImageView(color: UIColor) -> UIImageView {
        let imageView = UIImageView()
        imageView.backgroundColor = color
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        return imageView
    }

    /// 添加子视图与手势
    func addSubViews() {
        thumbSize = CGSize(width: kSliderButtonWH, height: kSliderButtonWH)
        sliderHeight = kProgressH
        backgroundColor = .clear

        addSubview(bgProgressView)
        addSubview(bufferProgressView)
        addSubview(sliderProgressView)
        addSubview(sliderButton)
        addSubview(loadingBarView)

        // 点击手势：点击滑杆直接跳转
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        self.tapGesture = tapGesture
        addGestureRecognizer(tapGesture)

        // 滑动手势：拖动滑块
        let panGesture = UIPanGestureRecognizer(target: self, action: #selector(sliderGesture(_:)))
        addGestureRecognizer(panGesture)
    }
}

// MARK: - 交互

private extension ZHHSliderView {
    /// 拖动手势分发：开始 / 移动 / 结束
    @objc func sliderGesture(_ gesture: UIGestureRecognizer) {
        switch gesture.state {
        case .began: sliderButtonTouchBegin(sliderButton)
        case .changed: sliderButtonDragMoving(sliderButton, point: gesture.location(in: bgProgressView))
        case .ended: sliderButtonTouchEnded(sliderButton)
        default: break
        }
    }

    /// 开始拖动：通知代理并放大滑块
    func sliderButtonTouchBegin(_ button: UIButton) {
        delegate?.sliderTouchBegan(value)
        guard animate else { return }
        UIView.animate(withDuration: kAnimate) { button.transform = CGAffineTransform(scaleX: 1.2, y: 1.2) }
    }

    /// 结束拖动：通知代理并还原滑块
    func sliderButtonTouchEnded(_ button: UIButton) {
        delegate?.sliderTouchEnded(value)
        guard animate else { return }
        UIView.animate(withDuration: kAnimate) { button.transform = .identity }
    }

    /// 拖动中：根据触摸点换算进度并通知代理
    func sliderButtonDragMoving(_ button: UIButton, point touchPoint: CGPoint) {
        let progress = progressValue(at: touchPoint, thumbWidth: button.zhh_width)
        let newValue = Float(progress)
        if value == newValue { return }

        isForward = value < newValue
        value = newValue
        delegate?.sliderValueDidChange(newValue)
    }

    /// 点击滑杆：换算进度、更新并通知代理
    @objc func tapped(_ tap: UITapGestureRecognizer) {
        let point = tap.location(in: bgProgressView)
        let progress = progressValue(at: point, thumbWidth: sliderButton.zhh_width)
        value = Float(progress)
        delegate?.sliderTapped(Float(progress))
    }

    /// 触摸点换算为 0...1；隐藏滑块时按整宽比例，避免半个滑块宽度偏移
    func progressValue(at touchPoint: CGPoint, thumbWidth: CGFloat) -> CGFloat {
        let width = max(bgProgressView.zhh_width, 1)
        if sliderButton.isHidden {
            return min(max(touchPoint.x / width, 0), 1)
        }
        return min(max((touchPoint.x - thumbWidth * 0.5) / width, 0), 1)
    }
}
