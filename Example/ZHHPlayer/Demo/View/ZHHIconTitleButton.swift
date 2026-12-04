//
//  ZHHIconTitleButton.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  从集金贝迁移：图标 + 文案按钮，支持图在上 / 下 / 左 / 右
//

import UIKit

/// 图标 + 文案按钮，支持图在上 / 下 / 左 / 右。
///
/// 典型使用场景：
/// - 上图下文：短视频右侧操作栏、分享面板、快捷入口
/// - 左图右文：操作条
///
/// 设计目标：
/// 1. 统一走 `UIButton.Configuration`，避免手改 `imageView` / `titleLabel` frame
/// 2. 图标尺寸可控，保证同栏视觉一致
/// 3. 兼容 `setImage` / `setTitle` / `setTitleColor` 状态刷新
final class ZHHIconTitleButton: UIButton {

    /// 图标相对文案的位置
    enum ImagePlacement: Hashable {
        /// 上图下文
        case top
        /// 下图上文
        case bottom
        /// 左图右文
        case leading
        /// 右图左文
        case trailing

        /// 映射到 `UIButton.Configuration.imagePlacement`
        var configurationEdge: NSDirectionalRectEdge {
            switch self {
            case .top: return .top
            case .bottom: return .bottom
            case .leading: return .leading
            case .trailing: return .trailing
            }
        }

        /// 对应排布下的标题对齐方式：上下居中，左右靠前
        var titleAlignment: UIButton.Configuration.TitleAlignment {
            switch self {
            case .top, .bottom: return .center
            case .leading, .trailing: return .leading
            }
        }
    }

    // MARK: - 布局配置

    /// 统一的图标尺寸（忽略原图像素大小，强制缩放到该值）
    private var iconSize: CGSize = CGSize(width: 32, height: 32)

    /// 图标与文字间距（对应 `imagePadding`）
    private var spacing: CGFloat = 6

    /// 文案字体，默认 12 medium
    private var titleFont: UIFont = .systemFont(ofSize: 12, weight: .medium)

    /// 图标相对文案位置，默认左图右文
    private var imagePlacement: ImagePlacement = .leading

    // MARK: - 初始化

    /// 使用 frame 初始化，走默认左图右文布局
    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 可配置布局的便捷初始化
    /// - Parameters:
    ///   - iconSize: 图标强制尺寸
    ///   - spacing: 图文间距
    ///   - titleFont: 文案字体；`nil` 时用默认 12 medium
    ///   - imagePlacement: 图标位置，默认 `.leading`
    convenience init(iconSize: CGSize, spacing: CGFloat = 6, titleFont: UIFont? = nil, imagePlacement: ImagePlacement = .leading) {
        self.init(frame: .zero)
        self.iconSize = iconSize
        self.spacing = spacing
        self.imagePlacement = imagePlacement
        if let titleFont { self.titleFont = titleFont }
        setNeedsUpdateConfiguration()
    }

    /// 统一完成基础 Configuration 与状态刷新回调挂载
    private func commonInit() {
        titleLabel?.numberOfLines = 2
        updateBaseConfiguration()
        configurationUpdateHandler = { [weak self] button in
            self?.refreshConfiguration(for: button)
        }
    }

    // MARK: - 状态同步

    /// 同步 `setImage` 到 Configuration，保证状态切换时图标及时刷新
    override func setImage(_ image: UIImage?, for state: UIControl.State) {
        super.setImage(image, for: state)
        setNeedsUpdateConfiguration()
    }

    /// 同步 `setTitle` 到 Configuration，保证状态切换时文案及时刷新
    override func setTitle(_ title: String?, for state: UIControl.State) {
        super.setTitle(title, for: state)
        setNeedsUpdateConfiguration()
    }

    /// 同步 `setTitleColor` 到 Configuration，保证状态切换时颜色及时刷新
    override func setTitleColor(_ color: UIColor?, for state: UIControl.State) {
        super.setTitleColor(color, for: state)
        setNeedsUpdateConfiguration()
    }

    // MARK: - 对外方法

    /// 更新图标尺寸并刷新布局
    /// - Parameter size: 新的图标强制尺寸
    func updateIconSize(_ size: CGSize) {
        iconSize = size
        setNeedsUpdateConfiguration()
    }

    /// 更新图文相对位置并刷新布局
    /// - Parameter placement: 新的图标位置
    func updateImagePlacement(_ placement: ImagePlacement) {
        imagePlacement = placement
        setNeedsUpdateConfiguration()
    }

    // MARK: - 私有方法

    /// 写入基础 Configuration（位置、间距、对齐、透明背景），不含图文内容
    private func updateBaseConfiguration() {
        var config = UIButton.Configuration.plain()
        config.imagePlacement = imagePlacement.configurationEdge
        config.imagePadding = spacing
        config.contentInsets = .zero
        config.titleAlignment = imagePlacement.titleAlignment
        config.background.backgroundColor = .clear
        configuration = config
    }

    /// 按当前控件状态刷新完整 Configuration（布局 + 标题 + 图标）
    /// - Parameter button: 触发 `configurationUpdateHandler` 的按钮实例
    private func refreshConfiguration(for button: UIButton) {
        var config = button.configuration ?? UIButton.Configuration.plain()
        // 图文相对位置与间距
        config.imagePlacement = imagePlacement.configurationEdge
        config.imagePadding = spacing
        config.contentInsets = .zero
        config.titleAlignment = imagePlacement.titleAlignment
        // 组件本身不设背景，有背景高亮由使用方自行处理
        config.background.backgroundColor = .clear

        // 文案：优先当前态，回落到 normal
        let title = button.title(for: button.state) ?? button.title(for: .normal) ?? ""
        let titleColor = button.titleColor(for: button.state) ?? button.titleColor(for: .normal) ?? .white
        config.attributedTitle = AttributedString(title, attributes: AttributeContainer([
            .font: titleFont,
            .foregroundColor: titleColor
        ]))

        // 图标：强制缩放到 iconSize，保持原色渲染
        if let image = button.image(for: button.state) ?? button.image(for: .normal) {
            config.image = resizedImage(image, size: iconSize).withRenderingMode(.alwaysOriginal)
        } else {
            config.image = nil
        }

        button.configuration = config
    }

    /// 将图片缩放到指定尺寸，保证同栏图标视觉一致
    /// - Parameters:
    ///   - image: 原始图片
    ///   - size: 目标尺寸
    /// - Returns: 缩放后的图片
    private func resizedImage(_ image: UIImage, size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
