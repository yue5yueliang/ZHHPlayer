//
//  PlayerListCell.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// 列表视频 Cell，移植自 ZFTableViewCell。
///
/// 职责：头像 + 昵称 + 封面（tag=100，即播放器容器）+ 中心播放按钮 + 标题 + 明暗遮罩 + 模糊背景；
/// 所有 frame 来自 `DemoTableCellLayout`，不使用 Auto Layout。
/// 用法：`cell.layout = layouts[row]`；需要白底样式时调用 `setNormalMode()`；明暗列表用 `showMaskView()` / `hideMaskView()`。
final class PlayerListCell: UITableViewCell {

    /// 复用标识
    static let reuseIdentifier = "PlayerListCell"

    /// 播放器容器 tag（对应 ZF kPlayerViewTag，与 `containerViewTag` 一致）
    static let playerContainerTag = 100

    /// 点击封面或中心播放按钮的回调（对应 ZFTableViewCellDelegate）
    var onPlayTapped: (() -> Void)?

    /// 头像
    let headImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        return imageView
    }()

    /// 昵称
    let nickNameLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = DemoTableCellLayout.textFont
        return label
    }()

    /// 封面，同时是播放器容器（tag=100）
    let coverImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.tag = PlayerListCell.playerContainerTag
        imageView.clipsToBounds = true
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    /// 中心播放按钮
    let playButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "icon_video_play"), for: .normal)
        return button
    }()

    /// 标题
    let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.numberOfLines = 0
        label.font = DemoTableCellLayout.textFont
        return label
    }()

    /// 明暗遮罩，覆盖整行
    let fullMaskView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        view.isUserInteractionEnabled = false
        return view
    }()

    /// 模糊背景图（视频区之外的高斯模糊）
    private let bgImgView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        return imageView
    }()

    /// 模糊效果层
    private let effectView = UIVisualEffectView(effect: UIBlurEffect(style: .dark))

    /// 封面点击手势
    private lazy var tapGesture = UITapGestureRecognizer(target: self, action: #selector(playClick))

    /// 布局模型；赋值后套用 frame 并加载头像 / 封面 / 文案
    var layout: DemoTableCellLayout? {
        didSet { updateLayout() }
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        // 复用时恢复中心播放按钮，避免上一行「正在播」状态串到新行。
        updatePlaying(false)
    }

    /// 当前行是否正在播：`videoView` 沉底时，需隐藏 Cell 自带的中心播放按钮，否则会盖在画面上。
    func updatePlaying(_ isPlaying: Bool) {
        playButton.isHidden = isPlaying
    }
}

// MARK: - 搭建

private extension PlayerListCell {

    /// 添加子视图（层级与 ZFTableViewCell 一致：模糊背景在封面之下）
    func setupUI() {
        contentView.addSubview(headImageView)
        contentView.addSubview(nickNameLabel)
        contentView.addSubview(bgImgView)
        bgImgView.addSubview(effectView)
        contentView.addSubview(coverImageView)
        coverImageView.addSubview(playButton)
        contentView.addSubview(titleLabel)
        contentView.addSubview(fullMaskView)
        contentView.backgroundColor = .black
        selectionStyle = .none

        playButton.addTarget(self, action: #selector(playClick), for: .touchUpInside)
        coverImageView.addGestureRecognizer(tapGesture)
    }

    /// 套用布局并刷新图文
    func updateLayout() {
        guard let layout else { return }

        // frame
        headImageView.frame = layout.headerRect
        nickNameLabel.frame = layout.nickNameRect
        coverImageView.frame = layout.videoRect
        bgImgView.frame = layout.videoRect
        effectView.frame = bgImgView.bounds
        titleLabel.frame = layout.titleLabelRect
        playButton.frame = layout.playButtonRect
        fullMaskView.frame = layout.maskViewRect

        // 图文：头像 / 封面 / 模糊背景由 Demo 侧 Kingfisher 加载
        let data = layout.data
        DemoImageLoading.setImage(headImageView, urlString: data.headURL, placeholder: UIImage(named: "ic_user_avatar_default"))
        DemoImageLoading.setImage(coverImageView, urlString: data.thumbnailURL)
        DemoImageLoading.setImage(bgImgView, urlString: data.thumbnailURL)
        nickNameLabel.text = data.nickName
        titleLabel.text = data.title
    }

    /// 点击封面 / 播放按钮
    @objc func playClick() {
        onPlayTapped?()
    }
}

// MARK: - 样式切换

extension PlayerListCell {

    /// 白底黑字普通样式：隐藏遮罩
    func setNormalMode() {
        fullMaskView.isHidden = true
        titleLabel.textColor = .black
        nickNameLabel.textColor = .black
        contentView.backgroundColor = .white
    }

    /// 显示遮罩（明暗列表中非当前播放的行变暗）
    func showMaskView() {
        UIView.animate(withDuration: 0.3) { self.fullMaskView.alpha = 1 }
    }

    /// 隐藏遮罩（明暗列表中当前播放的行变亮）
    func hideMaskView() {
        UIView.animate(withDuration: 0.3) { self.fullMaskView.alpha = 0 }
    }

    /// 不动画地设置遮罩，用于 cell 复用时按状态还原
    func setMaskAlpha(_ alpha: CGFloat) {
        fullMaskView.isHidden = false
        fullMaskView.alpha = alpha
    }
}
