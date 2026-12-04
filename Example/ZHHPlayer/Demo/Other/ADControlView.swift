//
//  ADControlView.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// 广告控制层，移植自 ZFADControlView。
///
/// 职责：右上角显示「跳过 N秒」倒计时按钮、右下角全屏按钮；准备阶段显示背景图，
/// 可播放后隐藏；广告期间忽略单击，不显示任何进度条。
/// 用法：`bind(session:)` 订阅进度；`skipCallback` / `fullScreenCallback` 由 VC 决定后续切换。
final class ADControlView: UIView {

    /// 点击跳过
    var skipCallback: (() -> Void)?

    /// 点击全屏
    var fullScreenCallback: (() -> Void)?

    /// 关联播放会话
    private weak var session: PlayerSession?

    /// 取消订阅
    private var cancelObservation: (() -> Void)?

    /// 准备阶段的背景图
    private let bgImgView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.backgroundColor = UIColor(white: 0.1, alpha: 1)
        return imageView
    }()

    /// 跳过按钮
    private let skipButton: UIButton = {
        let button = UIButton(type: .custom)
        button.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 13)
        button.setTitle("跳过", for: .normal)
        return button
    }()

    /// 全屏按钮
    private let fullScreenButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(ZHHUtilities.imageNamed("ic_player_fullscreen"), for: .normal)
        button.setImage(ZHHUtilities.imageNamed("ic_player_shrinkscreen"), for: .selected)
        button.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        return button
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(bgImgView)
        addSubview(skipButton)
        addSubview(fullScreenButton)
        skipButton.addTarget(self, action: #selector(skipButtonClick), for: .touchUpInside)
        fullScreenButton.addTarget(self, action: #selector(fullScreenButtonClick), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        cancelObservation?()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let viewWidth = bounds.width
        let viewHeight = bounds.height

        bgImgView.frame = bounds

        // 右上角跳过
        skipButton.frame = CGRect(x: viewWidth - 100, y: 20, width: 70, height: 30)
        skipButton.layer.cornerRadius = 15
        skipButton.layer.masksToBounds = true

        // 右下角全屏
        fullScreenButton.frame = CGRect(x: viewWidth - 30 - 20, y: viewHeight - 30 - 20, width: 30, height: 30)
        fullScreenButton.layer.cornerRadius = 15
        fullScreenButton.layer.masksToBounds = true
    }

    // MARK: - 绑定

    /// 绑定会话：广告视频 aspectFill，并订阅进度 / 加载态
    func bind(session: PlayerSession) {
        cancelObservation?()
        self.session = session
        session.scalingMode = .aspectFill
        bgImgView.isHidden = false
        cancelObservation = session.observe { [weak self] event in
            self?.handle(event)
        }
    }

    /// 同步全屏按钮选中态
    func updateFullscreenSelected(_ isFullscreen: Bool) {
        fullScreenButton.isSelected = isFullscreen
    }

    /// 点击跳过
    @objc private func skipButtonClick() {
        skipCallback?()
    }

    /// 点击全屏
    @objc private func fullScreenButtonClick() {
        fullScreenCallback?()
    }

    /// 处理会话事件：倒计时 + 背景显隐
    private func handle(_ event: PlayerEvent) {
        switch event {
        case let .timeUpdated(current, duration):
            let remain = max(0, Int(duration - current))
            skipButton.setTitle("跳过 \(remain)秒", for: .normal)
        case let .stateChanged(state):
            switch state {
            case .loading:
                bgImgView.isHidden = false
            case .ready, .playing, .buffering, .paused, .ended:
                bgImgView.isHidden = true
            default:
                break
            }
        default:
            break
        }
    }
}
