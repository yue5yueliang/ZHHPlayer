//
//  ZHHLoadingView.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  加载视图：上方圆环动画，下方实时下载网速。
//
import UIKit

// MARK: - ZHHLoadingView

/// 播放器加载视图（圆环 + 网速文案）。
///
/// 职责：上方为渐变圆环加载动画，下方实时显示当前下载网速（由 `ZHHNetworkSpeedMonitor` 通知驱动）。
/// 用法：缓冲时 `startAnimating()`，缓冲结束 `stopAnimating()`（会同时隐藏自身）。
public class ZHHLoadingView: UIView {
    // MARK: - 属性

    /// 渐变圆环加载动画
    private lazy var loadingView: ZHHGradientCircleIndicatorView = {
        let view = ZHHGradientCircleIndicatorView()
        view.color = .white
        view.lineWidth = 2.5
        view.duration = 1
        view.hidesWhenStopped = true
        return view
    }()

    /// 网速文字
    public private(set) lazy var speedTextLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 12.0)
        label.textAlignment = .center
        return label
    }()

    /// 网速监听器
    private lazy var speedMonitor = ZHHNetworkSpeedMonitor()

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        initialize()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        initialize()
    }

    deinit {
        speedMonitor.stopNetworkSpeedMonitor()
        NotificationCenter.default.removeObserver(self, name: ZHHDownloadNetworkSpeedNotificationKey, object: nil)
    }

    // MARK: - 布局

    public override func layoutSubviews() {
        super.layoutSubviews()

        let viewWidth = zhh_width
        let viewHeight = zhh_height

        // 圆环：水平居中，整体上移 10pt 给网速文字留位置
        let loadingSize: CGFloat = 36
        loadingView.frame = CGRect(x: (viewWidth - loadingSize) / 2, y: (viewHeight - loadingSize) / 2 - 10, width: loadingSize, height: loadingSize)

        // 网速文字：紧贴圆环下方，宽度铺满
        speedTextLabel.frame = CGRect(x: 0, y: loadingView.zhh_bottom + 5, width: viewWidth, height: 20)
    }
}

// MARK: - 对外方法

public extension ZHHLoadingView {
    /// 开始动画并显示
    func startAnimating() {
        loadingView.startAnimating()
        isHidden = false
    }

    /// 停止动画并隐藏
    func stopAnimating() {
        loadingView.stopAnimating()
        isHidden = true
    }
}

// MARK: - 私有辅助

private extension ZHHLoadingView {
    /// 搭建子视图并开始监听网速
    func initialize() {
        isUserInteractionEnabled = false
        isHidden = true
        addSubview(loadingView)
        addSubview(speedTextLabel)

        speedMonitor.startNetworkSpeedMonitor()
        NotificationCenter.default.addObserver(self, selector: #selector(networkSpeedChanged(_:)), name: ZHHDownloadNetworkSpeedNotificationKey, object: nil)
    }

    /// 下载网速变化通知回调：刷新网速文字
    @objc func networkSpeedChanged(_ sender: Notification) {
        speedTextLabel.text = sender.userInfo?[ZHHNetworkSpeedNotificationKey] as? String
    }
}
