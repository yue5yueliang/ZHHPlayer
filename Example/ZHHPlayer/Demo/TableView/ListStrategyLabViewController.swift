//
//  ListStrategyLabViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import SnapKit

/// 列表策略实验室：同一套 Feed UI，页内切换自动播 / 点击播 / 小窗 / 明暗。
///
/// 用法：顶部 Segment 切换子页面；切换时先卸掉旧子控制器，避免多播放器并存。
final class ListStrategyLabViewController: UIViewController {

    /// 策略枚举，与 Segment 下标一一对应
    fileprivate enum Strategy: Int, CaseIterable {
        case autoPlay
        case clickPlay
        case smallFloat
        case light

        var title: String {
            switch self {
            case .autoPlay: return "自动播"
            case .clickPlay: return "点击播"
            case .smallFloat: return "小窗"
            case .light: return "明暗"
            }
        }

        var hint: String {
            switch self {
            case .autoPlay: return "可见区域自动切播；点行进详情并回挂播放器"
            case .clickPlay: return "不自动播；点封面按钮或进详情才播"
            case .smallFloat: return "滑出可视区后右下角小窗继续播"
            case .light: return "只有当前应播行点亮，其余遮罩变暗"
            }
        }
    }

    /// 策略切换
    private lazy var segment: UISegmentedControl = {
        let control = UISegmentedControl(items: Strategy.allCases.map(\.title))
        control.selectedSegmentIndex = 0
        control.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        return control
    }()

    /// 当前策略说明
    private let hintLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabel
        label.numberOfLines = 2
        return label
    }()

    /// 子页面容器
    private let contentView = UIView()

    /// 当前展示的子控制器
    private var currentChild: UIViewController?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "列表策略实验室"
        view.backgroundColor = .systemBackground
        setupUI()
        setupConstraints()
        showStrategy(.autoPlay)
    }
}

// MARK: - 布局

private extension ListStrategyLabViewController {

    /// 添加顶栏与内容区
    func setupUI() {
        view.addSubview(segment)
        view.addSubview(hintLabel)
        view.addSubview(contentView)
    }

    /// 约束
    func setupConstraints() {
        segment.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(8)
            make.leading.trailing.equalToSuperview().inset(16)
        }
        hintLabel.snp.makeConstraints { make in
            make.top.equalTo(segment.snp.bottom).offset(8)
            make.leading.trailing.equalToSuperview().inset(16)
        }
        contentView.snp.makeConstraints { make in
            make.top.equalTo(hintLabel.snp.bottom).offset(8)
            make.leading.trailing.bottom.equalToSuperview()
        }
    }
}

// MARK: - 切换

private extension ListStrategyLabViewController {

    /// Segment 变更
    @objc func segmentChanged() {
        let index = segment.selectedSegmentIndex
        guard let strategy = Strategy(rawValue: index) else { return }
        showStrategy(strategy)
    }

    /// 切换到指定策略：替换子控制器
    func showStrategy(_ strategy: Strategy) {
        hintLabel.text = strategy.hint
        let next = makeChild(for: strategy)
        replaceChild(with: next)
    }

    /// 按策略创建已有差异化 Demo 页（复用实现，避免再写一套）
    func makeChild(for strategy: Strategy) -> UIViewController {
        switch strategy {
        case .autoPlay: return TableAutoPlayViewController()
        case .clickPlay: return TableClickPlayViewController()
        case .smallFloat: return TableSmallFloatViewController()
        case .light: return TableLightViewController()
        }
    }

    /// 卸掉旧子页、挂上新子页
    func replaceChild(with next: UIViewController) {
        if let current = currentChild {
            current.willMove(toParent: nil)
            current.view.removeFromSuperview()
            current.removeFromParent()
        }

        addChild(next)
        contentView.addSubview(next.view)
        next.view.snp.makeConstraints { make in make.edges.equalToSuperview() }
        next.didMove(toParent: self)

        // 子页自带导航标题会覆盖实验室标题，这里统一收口
        next.title = nil
        currentChild = next
    }
}
