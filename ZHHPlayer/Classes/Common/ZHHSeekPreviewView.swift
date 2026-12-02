//
//  ZHHSeekPreviewView.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  进度条上方的 seek 反馈：仅时间，或缩略图 + 时间。
//

import UIKit

// MARK: - ZHHSeekPreviewView

/// 拖动进度 / 横向滑动时，显示在进度条拇指上方的反馈。
///
/// 职责：默认只显示目标时间；开启缩略图后额外展示对应帧。
/// 用法：由 `ZHHPlayerControlView` 在手指按下期间更新，松手后隐藏。
public final class ZHHSeekPreviewView: UIView {
    // MARK: - 尺寸

    /// 仅时间模式最小宽度（`mm:ss / mm:ss` 约需 110+）
    public static let timeOnlyWidth: CGFloat = 120
    /// 仅时间模式高度
    public static let timeOnlyHeight: CGFloat = 32
    /// 缩略图模式宽度
    public static let thumbnailWidth: CGFloat = 120
    /// 缩略图模式高度（图 + 时间）
    public static let thumbnailHeight: CGFloat = 92
    /// 缩略图高度
    private static let imageHeight: CGFloat = 68
    /// 时间文案左右内边距合计
    private static let timeHorizontalPadding: CGFloat = 16

    // MARK: - 配置

    /// 是否显示缩略图；false 时仅时间胶囊
    public var showsThumbnail = false {
        didSet {
            guard showsThumbnail != oldValue else { return }
            imageView.isHidden = !showsThumbnail
            backgroundCapsule.isHidden = showsThumbnail
            setNeedsLayout()
        }
    }

    // MARK: - 子视图

    /// 仅时间模式下的半透明底
    private let backgroundCapsule: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.72)
        view.layer.cornerRadius = 8
        view.layer.masksToBounds = true
        return view
    }()

    /// 目标时刻画面（缩略图模式）
    public private(set) lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.backgroundColor = UIColor.white.withAlphaComponent(0.12)
        view.layer.cornerRadius = 6
        view.layer.masksToBounds = true
        view.isHidden = true
        return view
    }()

    /// 目标时间文字（等宽数字，避免拖动时宽度抖动）
    public private(set) lazy var timeLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        label.textAlignment = .center
        label.lineBreakMode = .byClipping
        return label
    }()

    /// 相对偏移文字（如 `+12s`），可为空
    public private(set) lazy var offsetLabel: UILabel = {
        let label = UILabel()
        label.textColor = UIColor.white.withAlphaComponent(0.75)
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.textAlignment = .center
        label.isHidden = true
        return label
    }()

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isHidden = true
        backgroundColor = .clear
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.3
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = 5
        addSubview(backgroundCapsule)
        addSubview(imageView)
        addSubview(timeLabel)
        addSubview(offsetLabel)
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 布局

    public override func layoutSubviews() {
        super.layoutSubviews()

        if showsThumbnail {
            imageView.frame = CGRect(x: 0, y: 0, width: bounds.width, height: Self.imageHeight)
            timeLabel.frame = CGRect(x: 0, y: imageView.zhh_bottom + 4, width: bounds.width, height: 16)
            offsetLabel.frame = .zero
            offsetLabel.isHidden = true
            backgroundCapsule.frame = .zero
        } else {
            backgroundCapsule.frame = bounds
            let hasOffset = !(offsetLabel.text?.isEmpty ?? true)
            offsetLabel.isHidden = !hasOffset
            if hasOffset {
                timeLabel.frame = CGRect(x: 4, y: 4, width: bounds.width - 8, height: 14)
                offsetLabel.frame = CGRect(x: 4, y: timeLabel.zhh_bottom, width: bounds.width - 8, height: 12)
            } else {
                timeLabel.frame = bounds.insetBy(dx: 4, dy: 0)
                offsetLabel.frame = .zero
            }
            imageView.frame = .zero
        }
    }
}

// MARK: - 对外方法

public extension ZHHSeekPreviewView {
    /// 当前模式对应的首选尺寸（按文案实测，保证 `00:08 / 00:30` 一类不被截断）
    var preferredSize: CGSize {
        if showsThumbnail {
            let textWidth = timeLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: 16)).width
            let width = max(Self.thumbnailWidth, ceil(textWidth) + Self.timeHorizontalPadding)
            return CGSize(width: width, height: Self.thumbnailHeight)
        }
        let hasOffset = !(offsetLabel.text?.isEmpty ?? true)
        let height: CGFloat = hasOffset ? 36 : Self.timeOnlyHeight
        let textWidth = timeLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: height)).width
        let width = max(Self.timeOnlyWidth, ceil(textWidth) + Self.timeHorizontalPadding)
        return CGSize(width: width, height: height)
    }

    /// 更新时间、可选偏移与缩略图
    ///
    /// - Parameters:
    ///   - timeText: 目标时间，如 `00:08 / 00:30`
    ///   - offsetText: 相对偏移，如 `+12s`；nil / 空则不显示
    ///   - image: 新缩略图；仅 `showsThumbnail` 为 true 时生效，nil 保留上一帧
    func update(timeText: String, offsetText: String?, image: UIImage?) {
        timeLabel.text = timeText
        offsetLabel.text = offsetText
        if showsThumbnail, let image = image {
            imageView.image = image
        }
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    /// 清空图片与文案并隐藏，避免松手后留下空胶囊背景
    func reset() {
        imageView.image = nil
        timeLabel.text = nil
        offsetLabel.text = nil
        offsetLabel.isHidden = true
        isHidden = true
        alpha = 1
    }
}
