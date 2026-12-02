//
//  DemoDouyinCell.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import SnapKit
import ZHHPlayer
import ZHHTextKit

/// 抖音样式 cell 的全屏观看回调
protocol DemoDouyinCellDelegate: AnyObject {
    /// 点击「全屏观看」（仅横屏视频显示）
    func douyinRotation()
}

/// 短视频 Cell 业务内容层（Example 自研，不属于库控制壳）。
///
/// 职责：整屏封面（tag=100，播放器容器）+ 右侧头像 / 点赞 / 评论 / 收藏 / 分享
/// + 左下简介（`ZHHTextLabel`，最多 3 行，超限「显示更多」）
/// + 横屏视频下方的「全屏观看」胶囊按钮。
/// 进度条 / 加载动画在 `DouyinControlView`，不放本层。
/// 用法：由 `DemoMediaScrollDouyinCell` 铺满使用。
final class DemoDouyinContentView: UIView {

    /// 收起时简介最多行数
    private static let titleMaxLineCount = 3

    /// 代理
    weak var delegate: DemoDouyinCellDelegate?

    /// 整屏封面，同时是播放器容器（tag=100）
    let coverImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.tag = PlayerListCell.playerContainerTag
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    /// 左下简介：最多 3 行，超出内联「显示更多 / 收起」（对齐集金贝 `ShortDramaEpisodeDetailInfoView`）
    private let titleLabel: ZHHTextLabel = {
        let label = ZHHTextLabel()
        var style = ZHHTextStyle()
        style.font = .systemFont(ofSize: 14, weight: .medium)
        style.textColor = UIColor.white.withAlphaComponent(0.9)
        style.truncationColor = UIColor.white.withAlphaComponent(0.9)
        style.truncationFont = .systemFont(ofSize: 14, weight: .bold)
        style.lineSpacing = 2
        label.style = style
        label.numberOfLines = DemoDouyinContentView.titleMaxLineCount
        label.collapsedLinkText = "显示更多"
        label.expandedLinkText = "收起"
        label.showsCollapsedToken = true
        label.showsExpandedToken = true
        label.truncationEllipsis = "…"
        return label
    }()

    /// 头像（右侧栏最上方）
    private let avatarImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.borderWidth = 1
        imageView.layer.borderColor = UIColor.white.cgColor
        imageView.layer.cornerRadius = 22
        imageView.image = UIImage(named: "ic_user_avatar_default")
        return imageView
    }()

    /// 点赞（上图下文，可切换选中态）
    private let likeButton = DemoDouyinContentView.makeToggleIconTitleButton(
        normalName: "ic_video_like_normal",
        selectedName: "ic_video_like_selected",
        title: "点赞"
    )

    /// 评论
    private let commentButton = DemoDouyinContentView.makeIconTitleButton(
        imageName: "ic_video_comment",
        title: "评论"
    )

    /// 收藏（上图下文，可切换选中态）
    private let collectButton = DemoDouyinContentView.makeToggleIconTitleButton(
        normalName: "ic_video_collect_normal",
        selectedName: "ic_video_collect_selected",
        title: "收藏"
    )

    /// 分享
    private let shareButton = DemoDouyinContentView.makeIconTitleButton(
        imageName: "ic_video_share",
        title: "分享"
    )

    /// 右侧操作栏：头像 + 点赞 / 评论 / 收藏 / 分享（对齐集金贝 stack）
    private lazy var actionStackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [avatarImageView, likeButton, commentButton, collectButton, shareButton])
        stack.axis = .vertical
        stack.spacing = 20
        stack.alignment = .center
        stack.distribution = .equalSpacing
        return stack
    }()

    /// 「全屏观看」：横屏视频时贴在画面下方居中
    private let fullscreenWatchButton: UIButton = {
        var config = UIButton.Configuration.plain()
        config.title = "全屏观看"
        config.baseForegroundColor = .white
        config.image = UIImage(systemName: "rectangle.landscape.rotate", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold))
        config.imagePadding = 4
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 12, weight: .bold)
            return outgoing
        }
        config.background.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        config.background.strokeColor = UIColor.white.withAlphaComponent(0.85)
        config.background.strokeWidth = 0.5
        config.background.cornerRadius = 11
        let button = UIButton(configuration: config)
        return button
    }()

    /// 「全屏观看」相对顶部的约束（按 aspectFit 画面底部动态更新）
    private var fullscreenWatchTopConstraint: Constraint?

    /// 媒资条目；赋值后刷新封面、标题与全屏按钮，并重置点赞 / 收藏态
    var data: PlayerMediaItem? {
        didSet { updateData() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        setupConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // ZHHTextLabel 需要明确排版宽度才能正确截断 / 展开
        let titleWidth = titleLabel.bounds.width
        if titleWidth > 0, abs(titleLabel.preferredMaxLayoutWidth - titleWidth) > 0.5 {
            titleLabel.preferredMaxLayoutWidth = titleWidth
        }
        // 仅动态更新「全屏观看」贴画面底部的位置
        updateFullscreenWatchPosition()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard previousTraitCollection?.hasDifferentColorAppearance(comparedTo: traitCollection) == true else { return }
        avatarImageView.layer.borderColor = UIColor.white.resolvedColor(with: traitCollection).cgColor
    }
}

// MARK: - 布局

private extension DemoDouyinContentView {

    /// 添加子视图并绑定事件
    func setupUI() {
        backgroundColor = .black
        addSubview(coverImageView)
        addSubview(titleLabel)
        addSubview(actionStackView)
        addSubview(fullscreenWatchButton)
        likeButton.addTarget(self, action: #selector(likeClick), for: .touchUpInside)
        collectButton.addTarget(self, action: #selector(collectClick), for: .touchUpInside)
        fullscreenWatchButton.addTarget(self, action: #selector(rotationClick), for: .touchUpInside)
        titleLabel.onTapExpand = { [weak self] _ in
            self?.setNeedsLayout()
            self?.layoutIfNeeded()
        }
    }

    /// SnapKit 约束（右侧栏对齐集金贝 60×60）
    func setupConstraints() {
        coverImageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        // 右侧操作栏：抬高，避免分享贴进度条 / 底边
        actionStackView.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-10)
            make.bottom.equalToSuperview().offset(-80)
            make.width.equalTo(60)
        }
        avatarImageView.snp.makeConstraints { make in
            make.size.equalTo(44)
        }
        [likeButton, commentButton, collectButton, shareButton].forEach { button in
            button.snp.makeConstraints { make in
                make.size.equalTo(CGSize(width: 60, height: 60))
            }
        }
        // 左下简介：贴视频区底边向上，右侧避开操作栏
        titleLabel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(16)
            make.bottom.equalToSuperview().offset(-16)
            make.trailing.equalTo(actionStackView.snp.leading).offset(-12)
        }
        fullscreenWatchButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            fullscreenWatchTopConstraint = make.top.equalToSuperview().offset(0).constraint
        }
    }
}

// MARK: - 数据与交互

private extension DemoDouyinContentView {

    /// 刷新封面 / 头像与文案；复用时重置点赞 / 收藏 / 展开态
    func updateData() {
        // 复用清空：先丢掉旧文案与展开态，避免滑出屏幕后串到下一条
        titleLabel.isExpanded = false
        titleLabel.text = nil
        likeButton.isSelected = false
        collectButton.isSelected = false
        guard let data else {
            fullscreenWatchButton.isHidden = true
            return
        }
        DemoImageLoading.setImage(coverImageView, urlString: data.thumbnailURL)
        DemoImageLoading.setImage(avatarImageView, urlString: data.headURL, placeholder: UIImage(named: "ic_user_avatar_default"))
        titleLabel.text = data.title
        fullscreenWatchButton.isHidden = !(data.videoWidth > data.videoHeight)
        setNeedsLayout()
    }

    /// 按 aspectFit 画面底部更新「全屏观看」位置与圆角
    func updateFullscreenWatchPosition() {
        guard !fullscreenWatchButton.isHidden, bounds.width > 0, bounds.height > 0 else { return }
        let size = fullscreenWatchButton.intrinsicContentSize
        let height = max(size.height, 1)
        let videoRect = aspectFitVideoRect()
        let y = min(videoRect.maxY + 10, bounds.height - height - 16)
        fullscreenWatchTopConstraint?.update(offset: y)
        var config = fullscreenWatchButton.configuration ?? .plain()
        config.background.cornerRadius = height / 2
        fullscreenWatchButton.configuration = config
    }

    /// 封面按视频比例 aspectFit 后的显示区域
    func aspectFitVideoRect() -> CGRect {
        guard let data, data.videoWidth > 0, data.videoHeight > 0, bounds.width > 0, bounds.height > 0 else {
            return bounds
        }
        let videoRatio = data.videoWidth / data.videoHeight
        let viewRatio = bounds.width / bounds.height
        if videoRatio > viewRatio {
            let height = bounds.width / videoRatio
            return CGRect(x: 0, y: (bounds.height - height) / 2, width: bounds.width, height: height)
        }
        let width = bounds.height * videoRatio
        return CGRect(x: (bounds.width - width) / 2, y: 0, width: width, height: bounds.height)
    }

    /// 点赞切换选中态（Demo 本地反馈）
    @objc func likeClick() {
        likeButton.isSelected.toggle()
    }

    /// 收藏切换选中态（Demo 本地反馈）
    @objc func collectClick() {
        collectButton.isSelected.toggle()
    }

    /// 响应「全屏观看」
    @objc func rotationClick() {
        delegate?.douyinRotation()
    }

    /// 创建上图下文操作按钮（对齐集金贝 `makeIconTitleButton`）
    static func makeIconTitleButton(imageName: String, title: String) -> ZHHIconTitleButton {
        let button = ZHHIconTitleButton(iconSize: CGSize(width: 40, height: 40), imagePlacement: .top)
        button.setImage(UIImage(named: imageName), for: .normal)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        return button
    }

    /// 创建可切换选中态的上图下文按钮
    static func makeToggleIconTitleButton(normalName: String, selectedName: String, title: String) -> ZHHIconTitleButton {
        let button = makeIconTitleButton(imageName: normalName, title: title)
        button.setImage(UIImage(named: selectedName), for: .selected)
        return button
    }
}
