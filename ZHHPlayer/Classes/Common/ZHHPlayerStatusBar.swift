//
//  ZHHPlayerStatusBar.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  横屏全屏自定义状态栏：展示网络、时间与电量。
//
import UIKit

// MARK: - ZHHPlayerStatusBar

/// 横屏全屏时使用的自定义状态栏（网络 / 时间 / 电量）。
///
/// 职责：系统状态栏在横屏下不可见时，由控制层自行绘制；布局为左网络、中时间、右电量。
/// 用法：横屏显示时 `startTimer()`，隐藏时 `destroyTimer()`；`refreshTime` 控制刷新间隔。
/// 布局：横向三段等分 Stack，保证时间在状态栏几何中心。
public class ZHHPlayerStatusBar: UIView {
    // MARK: - 属性

    /// 刷新时间间隔，默认 3 秒
    public var refreshTime: TimeInterval = 3.0
    /// 左右内容边距（由横屏壳传入；为 0 时不加额外 inset）。
    public var contentInsets: UIEdgeInsets = .zero {
        didSet { updateContentInsets() }
    }

    /// 左中右等分容器，保证中间格几何居中。
    private lazy var contentStackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [leftStackView, centerStackView, rightStackView])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    /// 左侧：网络
    private lazy var leftStackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [networkLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .fill
        return stack
    }()

    /// 中间：时间（格内居中）
    private lazy var centerStackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [dateLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .fill
        return stack
    }()

    /// 右侧：电量文案 + 图标（左弹性占位，整体贴右）
    private lazy var rightStackView: UIStackView = {
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let stack = UIStackView(arrangedSubviews: [spacer, batteryLabel, batteryView])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 5
        stack.distribution = .fill
        return stack
    }()

    /// 时间
    private lazy var dateLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 12)
        label.textAlignment = .center
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }()

    /// 电池容器
    private lazy var batteryView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        let width = view.widthAnchor.constraint(equalToConstant: 22)
        let height = view.heightAnchor.constraint(equalToConstant: 10)
        // 略低于 required：父视图短暂 0 尺寸时不刷不可满足约束；定帧后仍能撑开
        width.priority = UILayoutPriority(999)
        height.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([width, height])
        return view
    }()

    /// 充电标识
    private lazy var batteryImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.frame = CGRect(x: 6, y: -1, width: 8, height: 12)
        imageView.image = ZHHUtilities.imageNamed("ic_player_battery")
        return imageView
    }()

    /// 电量填充层
    private lazy var batteryLayer: CAShapeLayer = {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let batteryLevel = CGFloat(UIDevice.current.batteryLevel)
        let path = UIBezierPath(roundedRect: CGRect(x: 1.5, y: 1.5, width: (20 - 3) * batteryLevel, height: 10 - 3), cornerRadius: 2)

        let layer = CAShapeLayer()
        layer.lineWidth = 1
        layer.strokeColor = UIColor.clear.cgColor
        layer.path = path.cgPath
        layer.fillColor = UIColor.white.cgColor
        return layer
    }()

    /// 电池边框层
    private lazy var batteryBoundLayer: CAShapeLayer = {
        let path = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 20, height: 10), cornerRadius: 2.5)

        let layer = CAShapeLayer()
        layer.lineWidth = 1
        layer.strokeColor = UIColor.white.withAlphaComponent(0.8).cgColor
        layer.path = path.cgPath
        layer.fillColor = nil
        return layer
    }()

    /// 电池正极层
    private lazy var batteryPositiveLayer: CAShapeLayer = {
        let path = UIBezierPath(roundedRect: CGRect(x: 22, y: 3, width: 1, height: 3), byRoundingCorners: [.topRight, .bottomRight], cornerRadii: CGSize(width: 2, height: 2))

        let layer = CAShapeLayer()
        layer.lineWidth = 0.5
        layer.strokeColor = UIColor.white.withAlphaComponent(0.8).cgColor
        layer.path = path.cgPath
        layer.fillColor = UIColor.white.withAlphaComponent(0.8).cgColor
        return layer
    }()

    /// 电量百分比
    private lazy var batteryLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 11)
        label.textAlignment = .right
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }()

    /// 网络状态（纯文字；横屏状态栏靠左，与时间、电量形成左中右）
    private lazy var networkLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 11)
        label.textAlignment = .left
        label.text = "Wi-Fi"
        label.setContentHuggingPriority(.required, for: .horizontal)
        return label
    }()

    /// 定时刷新的计时器
    private var timer: Timer?

    /// 时间格式化器（跟随系统区域）
    private lazy var dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    /// 主 Stack 相对四边的约束，随 contentInsets 更新常量。
    private var stackConstraints: [NSLayoutConstraint] = []

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit {
        destroyTimer()
        NotificationCenter.default.removeObserver(self)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        // 外层用 frame 定尺寸：未定帧前不挂边缘约束，避免 width/height == 0 与 Stack spacing 冲突
        updateStackConstraintsForBounds()
    }
}

// MARK: - 对外方法

public extension ZHHPlayerStatusBar {
    /// 开始定时刷新（立即刷新一次，common 模式）
    func startTimer() {
        destroyTimer()

        let timer = Timer(timeInterval: refreshTime, repeats: true) { [weak self] _ in self?.update() }
        self.timer = timer
        RunLoop.current.add(timer, forMode: .common)
        timer.fire()
    }

    /// 销毁定时器
    func destroyTimer() {
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - 搭建与通知

private extension ZHHPlayerStatusBar {
    /// 添加 Stack 层级并注册电量 / 区域 / 网络通知
    func setup() {
        // 保持默认 translatesAutoresizingMaskIntoConstraints = true：
        // 横屏壳用 frame 定本控件宽高，关掉会导致宽度塌成 intrinsic，左中右挤成一团。

        // 左中右三段 Stack（约束延后到有非零 bounds 再激活，见 updateStackConstraintsForBounds）
        addSubview(contentStackView)
        contentStackView.isHidden = true
        stackConstraints = [
            contentStackView.topAnchor.constraint(equalTo: topAnchor),
            contentStackView.bottomAnchor.constraint(equalTo: bottomAnchor),
            contentStackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            contentStackView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ]
        updateContentInsets()

        // 电池：边框、正极、电量填充，以及充电闪电标识
        batteryView.layer.addSublayer(batteryBoundLayer)
        batteryView.layer.addSublayer(batteryPositiveLayer)
        batteryView.layer.addSublayer(batteryLayer)
        batteryView.addSubview(batteryImageView)

        // 通知：电量、充电状态、区域、网络
        UIDevice.current.isBatteryMonitoringEnabled = true
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(batteryLevelDidChangeNotification(_:)), name: UIDevice.batteryLevelDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(batteryStateDidChangeNotification(_:)), name: UIDevice.batteryStateDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(localeDidChangeNotification(_:)), name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        ZHHNetworkPathMonitor.setup()
        center.addObserver(self, selector: #selector(networkDidChangeNotification(_:)), name: .ZHHNetworkTypeDidChangedNotification, object: nil)
    }

    /// 把 contentInsets 写到主 Stack 边距约束上。
    func updateContentInsets() {
        guard stackConstraints.count == 4 else { return }
        stackConstraints[0].constant = contentInsets.top
        stackConstraints[1].constant = -contentInsets.bottom
        stackConstraints[2].constant = contentInsets.left
        stackConstraints[3].constant = -contentInsets.right
    }

    /// 仅在父视图已用 frame 定出非零尺寸时激活边缘约束，避免 0 宽高与 Stack 冲突刷屏。
    func updateStackConstraintsForBounds() {
        let ready = bounds.width > 0.5 && bounds.height > 0.5
        let isActive = stackConstraints.first?.isActive == true
        guard ready != isActive else {
            if ready { contentStackView.isHidden = false }
            return
        }
        if ready {
            updateContentInsets()
            NSLayoutConstraint.activate(stackConstraints)
            contentStackView.isHidden = false
        } else {
            NSLayoutConstraint.deactivate(stackConstraints)
            contentStackView.isHidden = true
        }
    }

    /// 电量变化
    @objc func batteryLevelDidChangeNotification(_ noti: Notification) {
        update()
    }

    /// 充电状态变化
    @objc func batteryStateDidChangeNotification(_ noti: Notification) {
        update()
    }

    /// 系统区域变化：更新时间格式
    @objc func localeDidChangeNotification(_ noti: Notification) {
        dateFormatter.locale = Locale.current
        update()
    }

    /// 网络状态变化：刷新网络文字
    @objc func networkDidChangeNotification(_ noti: Notification) {
        networkLabel.text = networkStatus()
    }
}

// MARK: - 刷新

private extension ZHHPlayerStatusBar {
    /// 刷新时间与电池
    func update() {
        updateDate()
        updateBattery()
    }

    /// 刷新时间文字，去掉 12 小时制的 AM / PM 符号
    func updateDate() {
        var dateString = dateFormatter.string(from: Date())
        if let range = dateString.range(of: dateFormatter.amSymbol) {
            dateString.removeSubrange(range)
        } else if let range = dateString.range(of: dateFormatter.pmSymbol) {
            dateString.removeSubrange(range)
        }
        dateLabel.text = dateString.trimmingCharacters(in: .whitespaces)
    }

    /// 刷新电池填充宽度、颜色、充电标识与百分比文字
    func updateBattery() {
        UIDevice.current.isBatteryMonitoringEnabled = true

        // -1 表示模拟器，按满电显示
        var batteryLevel = CGFloat(UIDevice.current.batteryLevel)
        if batteryLevel < 0 { batteryLevel = 1.0 }

        let rect = CGRect(x: 1.5, y: 1.5, width: (20 - 3) * batteryLevel, height: 10 - 3)
        let batteryPath = UIBezierPath(roundedRect: rect, cornerRadius: 2)

        // 充电 / 充满时显示闪电标识
        let batteryState = UIDevice.current.batteryState
        let isCharging = batteryState == .charging || batteryState == .full
        batteryImageView.isHidden = !isCharging

        // 颜色优先级：低电量模式 > 充电 > 电量低 > 正常
        let batteryColor: UIColor
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            batteryColor = ZHHUtilities.color(hex: 0xF9CF0E)
        } else if isCharging {
            batteryColor = ZHHUtilities.color(hex: 0x37CB46)
        } else if batteryLevel <= 0.2 {
            batteryColor = ZHHUtilities.color(hex: 0xF02C2D)
        } else {
            batteryColor = .white
        }

        batteryLayer.strokeColor = UIColor.clear.cgColor
        batteryLayer.path = batteryPath.cgPath
        batteryLayer.fillColor = batteryColor.cgColor
        batteryLabel.text = String(format: "%.0f%%", batteryLevel * 100)
    }

    /// 当前网络类型文字
    func networkStatus() -> String {
        switch ZHHNetworkPathMonitor.currentNetworkType() {
        case .wifi, .wiredEthernet, .loopback: return "Wi-Fi"
        case .offline: return "无网络"
        case .cellular2G: return "2G"
        case .cellular3G: return "3G"
        case .cellular4G, .cellular: return "4G"
        case .cellular5G: return "5G"
        case .unknown: return "未知"
        }
    }
}
