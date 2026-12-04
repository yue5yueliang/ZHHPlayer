//
//  DemoSeekHudView.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  对齐集金贝 SeekHudView：长按快进时底部盖层 + 快进动画文案（Demo 无 Lottie，用 SF Symbol 脉冲代替）
//

import UIKit
import SnapKit

/// 长按快进盖层：铺满宿主底部 TabBar 占位，显示「2.0 倍速快进中」与快进三角动画。
final class DemoSeekHudView: UIView {

    /// 倍率高亮色（对齐集金贝 `#FF8A1F`）
    private static let speedColor = UIColor(red: 1, green: 138 / 255, blue: 31 / 255, alpha: 1)

    /// 内容行：快进图标 + 文案
    private let contentStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        return stack
    }()

    /// 快进三角（SF Symbol 脉冲代替 Lottie）
    private let fastIconView: UIImageView = {
        let config = UIImage.SymbolConfiguration(pointSize: 18, weight: .bold)
        let imageView = UIImageView(image: UIImage(systemName: "forward.fill", withConfiguration: config))
        imageView.tintColor = .white
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    /// 「2.0 倍速快进中」
    private let textLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textAlignment = .center
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        setupConstraints()
        isHidden = true
        alpha = 0
        isUserInteractionEnabled = false
        update(speed: 2.0)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 按当前快进倍率刷新文案
    func update(speed: Float) {
        let speedText = String(format: "%.1f", speed)
        let full = "\(speedText) 倍速快进中"
        let attributed = NSMutableAttributedString(
            string: full,
            attributes: [
                .font: UIFont.systemFont(ofSize: 14, weight: .medium),
                .foregroundColor: UIColor.white
            ]
        )
        attributed.addAttributes(
            [
                .font: UIFont.systemFont(ofSize: 14, weight: .semibold),
                .foregroundColor: Self.speedColor
            ],
            range: NSRange(location: 0, length: (speedText as NSString).length)
        )
        textLabel.attributedText = attributed
    }

    /// fade 显隐
    func setVisible(_ visible: Bool, animated: Bool = true) {
        if visible { isHidden = false }
        let targetAlpha: CGFloat = visible ? 1 : 0
        guard animated else {
            alpha = targetAlpha
            if !visible { isHidden = true }
            return
        }
        UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) { [weak self] in
            self?.alpha = targetAlpha
        } completion: { [weak self] _ in
            guard let self, !visible else { return }
            self.isHidden = true
        }
    }

    /// 进入快进：图标脉冲
    func playAppearFeedback() {
        fastIconView.layer.removeAnimation(forKey: "pulse")
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 1
        animation.toValue = 0.35
        animation.duration = 0.35
        animation.autoreverses = true
        animation.repeatCount = .infinity
        fastIconView.layer.add(animation, forKey: "pulse")
    }

    /// 结束快进：停脉冲
    func stopAppearFeedback() {
        fastIconView.layer.removeAnimation(forKey: "pulse")
        fastIconView.alpha = 1
    }
}

// MARK: - 布局

private extension DemoSeekHudView {

    func setupUI() {
        backgroundColor = UIColor.black.withAlphaComponent(0.88)
        clipsToBounds = true
        addSubview(contentStackView)
        contentStackView.addArrangedSubview(fastIconView)
        contentStackView.addArrangedSubview(textLabel)
    }

    func setupConstraints() {
        // 文案落在 TabBar 内容带（上 49pt）垂直居中，避开 Home Indicator
        contentStackView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalTo(snp.top).offset(DemoCommon.tabBarContentHeight / 2)
            make.leading.greaterThanOrEqualToSuperview().offset(12)
            make.trailing.lessThanOrEqualToSuperview().offset(-12)
        }
        fastIconView.snp.makeConstraints { make in
            make.size.equalTo(22)
        }
    }
}
