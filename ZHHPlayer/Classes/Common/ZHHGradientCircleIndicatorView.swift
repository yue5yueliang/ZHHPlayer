//
//  ZHHGradientCircleIndicatorView.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  渐变拖尾圆环旋转 Loading 指示器。
//
import UIKit

// MARK: - ZHHGradientCircleIndicatorView

/// 渐变圆环指示器（旋转 Loading）。
///
/// 职责：左右半圆渐变遮罩拼出拖尾效果，匀速旋转表示加载中。
/// 用法：缓冲时 `startAnimating()`，结束时 `stopAnimating()`；可调 `color` / `lineWidth` / `duration`。
final class ZHHGradientCircleIndicatorView: UIView {
    // MARK: - 可配置属性

    /// 圆环主色
    var color: UIColor = .white {
        didSet { updateGradientColors() }
    }

    /// 圆环线宽
    var lineWidth: CGFloat = 3 {
        didSet { setNeedsLayout() }
    }

    /// 旋转一圈耗时
    var duration: TimeInterval = 1.0

    /// 渐变透明度锚点，越大尾部越实
    var colorLocation: CGFloat = 0.7

    /// 停止动画后是否隐藏
    var hidesWhenStopped = false {
        didSet { isHidden = !isAnimating && hidesWhenStopped }
    }

    /// 是否正在动画
    private(set) var isAnimating = false

    // MARK: - 图层

    /// 圆环描边层，承载 path 与旋转动画
    private let shapeLayer: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.fillColor = nil
        layer.lineCap = .round
        layer.lineJoin = .round
        layer.contentsScale = UIScreen.main.scale
        return layer
    }()

    /// 左半渐变，由实色过渡到半透明
    private let leftGradientLayer: CAGradientLayer = {
        let layer = CAGradientLayer()
        layer.startPoint = CGPoint(x: 0.0, y: 0.0)
        layer.endPoint = CGPoint(x: 0.0, y: 1.0)
        return layer
    }()

    /// 右半渐变，由透明过渡到半透明，与左侧拼接成拖尾效果
    private let rightGradientLayer: CAGradientLayer = {
        let layer = CAGradientLayer()
        layer.startPoint = CGPoint(x: 0.0, y: 0.0)
        layer.endPoint = CGPoint(x: 0.0, y: 1.0)
        return layer
    }()

    /// 渐变遮罩容器，作为 `shapeLayer.mask` 控制圆环上的颜色分布
    private let maskLayer = CALayer()

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        maskLayer.addSublayer(rightGradientLayer)
        maskLayer.addSublayer(leftGradientLayer)
        shapeLayer.mask = maskLayer
        layer.addSublayer(shapeLayer)
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 布局

    public override func layoutSubviews() {
        super.layoutSubviews()
        let containerSize = bounds.size
        guard containerSize.width > 0, containerSize.height > 0 else { return }

        shapeLayer.frame = CGRect(origin: .zero, size: containerSize)
        shapeLayer.lineWidth = lineWidth
        shapeLayer.strokeColor = color.cgColor

        let radius = (min(containerSize.height, containerSize.width) - lineWidth) * 0.5
        let center = CGPoint(x: containerSize.width * 0.5, y: containerSize.height * 0.5)
        shapeLayer.path = UIBezierPath(arcCenter: center, radius: radius, startAngle: -0.5 * .pi, endAngle: 1.5 * .pi, clockwise: true).cgPath

        // 线宽参与描边起点，避免圆环接头处出现缺口
        let strokeStart = lineWidth * 0.5 / (min(containerSize.height, containerSize.width) + lineWidth)
        leftGradientLayer.frame = CGRect(x: 0, y: 0, width: (containerSize.width + lineWidth) * 0.5, height: containerSize.height)
        rightGradientLayer.frame = CGRect(x: (containerSize.width + lineWidth) * 0.5, y: 0, width: containerSize.width * 0.5, height: containerSize.height)
        maskLayer.frame = shapeLayer.bounds
        shapeLayer.strokeStart = strokeStart
        updateGradientColors(strokeStart: strokeStart)

        if isAnimating { startRotationIfNeeded() }
    }
}

// MARK: - 对外方法

extension ZHHGradientCircleIndicatorView {
    /// 开始旋转动画并显示
    func startAnimating() {
        guard !isAnimating else { return }
        isAnimating = true
        if hidesWhenStopped { isHidden = false }
        startRotationIfNeeded()
    }

    /// 停止旋转动画；`hidesWhenStopped` 为 true 时隐藏
    func stopAnimating() {
        guard isAnimating else { return }
        isAnimating = false
        shapeLayer.removeAnimation(forKey: "transform.rotation")
        if hidesWhenStopped { isHidden = true }
    }
}

// MARK: - 私有辅助

private extension ZHHGradientCircleIndicatorView {
    /// 按当前 `color` 与描边起点刷新左右渐变颜色
    func updateGradientColors(strokeStart: CGFloat? = nil) {
        let start = strokeStart ?? shapeLayer.strokeStart
        leftGradientLayer.colors = [color, color.withAlphaComponent(colorLocation - start)].map { $0.cgColor }
        rightGradientLayer.colors = [color.withAlphaComponent(0.0), color.withAlphaComponent(colorLocation)].map { $0.cgColor }
    }

    /// 启动匀速旋转，避免重复添加动画
    func startRotationIfNeeded() {
        guard shapeLayer.animation(forKey: "transform.rotation") == nil else { return }
        let animation = CABasicAnimation(keyPath: "transform.rotation")
        animation.byValue = 2.0 * Float.pi
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        animation.fillMode = .forwards
        shapeLayer.add(animation, forKey: "transform.rotation")
    }
}
