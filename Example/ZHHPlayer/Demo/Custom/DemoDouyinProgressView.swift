//
//  DemoDouyinProgressView.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  短视频细进度条 + 抖音式加载动画（业务 / Demo 自绘，不依赖库 ZHHSliderView 皮肤）
//

import UIKit

/// 短视频底部细进度：底轨 + 已播进度；缓冲时亮段居中撑开并淡出（抖音观感）。
///
/// 仅供 Example 短视频控制层使用；库内核只提供 `progress` / `loadState`。
final class DemoDouyinProgressView: UIView {

    /// 已播进度 0...1
    var progress: Float = 0 {
        didSet {
            let clamped = progress.isNaN ? 0 : min(max(progress, 0), 1)
            if progress != clamped {
                progress = clamped
                return
            }
            setNeedsLayout()
        }
    }

    /// 是否正在加载动画
    private(set) var isLoading = false

    /// 底轨
    private let trackView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.2)
        return view
    }()

    /// 已播进度
    private let progressView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        return view
    }()

    /// 加载亮段
    private let loadingBarView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.isHidden = true
        return view
    }()

    /// 轨高
    private let trackHeight: CGFloat = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        addSubview(trackView)
        addSubview(progressView)
        addSubview(loadingBarView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let y = (bounds.height - trackHeight) / 2
        trackView.frame = CGRect(x: 0, y: y, width: bounds.width, height: trackHeight)
        progressView.frame = CGRect(x: 0, y: y, width: bounds.width * CGFloat(progress), height: trackHeight)
        // 加载中不改 loading 几何，避免打断动画
        if !isLoading {
            loadingBarView.frame = .zero
        }
    }

    /// 开始抖音式加载：藏已播条，亮段约 18% 宽居中撑满并淡出，循环
    func startLoading() {
        guard !isLoading else { return }
        isLoading = true
        progressView.isHidden = true
        setNeedsLayout()
        layoutIfNeeded()
        prepareLoadingBarLayout()

        loadingBarView.isHidden = false
        loadingBarView.alpha = 1
        loadingBarView.layer.removeAllAnimations()
        loadingBarView.layer.add(makeLoadingAnimation(), forKey: "douyin_loading")
    }

    /// 结束加载，恢复已播条
    func stopLoading() {
        isLoading = false
        progressView.isHidden = false
        loadingBarView.layer.removeAllAnimations()
        loadingBarView.transform = .identity
        loadingBarView.alpha = 1
        loadingBarView.isHidden = true
        setNeedsLayout()
    }

    /// 进度归零并停加载
    func reset() {
        stopLoading()
        progress = 0
    }
}

// MARK: - 加载动画

private extension DemoDouyinProgressView {

    func prepareLoadingBarLayout() {
        let trackWidth = max(bounds.width, 1)
        let barWidth = max(trackWidth * 0.18, 28)
        loadingBarView.bounds = CGRect(x: 0, y: 0, width: barWidth, height: trackHeight)
        loadingBarView.center = CGPoint(x: trackWidth * 0.5, y: bounds.height * 0.5)
        loadingBarView.layer.cornerRadius = trackHeight * 0.5
        loadingBarView.layer.masksToBounds = true
        loadingBarView.layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
    }

    func makeLoadingAnimation() -> CAAnimation {
        let trackWidth = max(bounds.width, 1)
        let barWidth = max(loadingBarView.bounds.width, 1)
        let scaleX = trackWidth / barWidth

        let scaleAnimation = CABasicAnimation(keyPath: "transform.scale.x")
        scaleAnimation.fromValue = 1
        scaleAnimation.toValue = scaleX

        let opacityAnimation = CABasicAnimation(keyPath: "opacity")
        opacityAnimation.fromValue = 1
        opacityAnimation.toValue = 0

        let group = CAAnimationGroup()
        group.animations = [scaleAnimation, opacityAnimation]
        group.duration = 0.85
        group.repeatCount = .greatestFiniteMagnitude
        group.timingFunction = CAMediaTimingFunction(name: .easeIn)
        group.isRemovedOnCompletion = false
        group.fillMode = .forwards
        return group
    }
}
