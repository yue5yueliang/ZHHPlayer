//
//  PlayerCollectionCell.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// 集合视图视频 Cell，移植自 ZFCollectionViewCell。
///
/// 职责：整格封面（tag=100，即播放器容器）+ 居中播放按钮；封面使用 demo_feed 缩略图。
/// 用法：`cell.data = item`；`playBlock` 回调点击播放按钮；个人主页网格可隐藏播放按钮。
final class PlayerCollectionCell: UICollectionViewCell {

    /// 复用标识
    static let reuseIdentifier = "PlayerCollectionCell"

    /// 播放器容器 tag（与 `PlayerListCell` 一致）
    static let playerContainerTag = PlayerListCell.playerContainerTag

    /// 播放按钮点击回调
    var playBlock: ((UIButton) -> Void)?

    /// 封面，同时是播放器容器（tag=100）
    let coverImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.tag = PlayerCollectionCell.playerContainerTag
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        return imageView
    }()

    /// 居中播放按钮
    let playButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "icon_video_play"), for: .normal)
        return button
    }()

    /// 媒资条目；赋值后加载封面
    var data: PlayerMediaItem? {
        didSet { DemoImageLoading.setImage(coverImageView, urlString: data?.thumbnailURL) }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(coverImageView)
        coverImageView.addSubview(playButton)
        playButton.addTarget(self, action: #selector(playButtonClick(_:)), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        updatePlaying(false)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        coverImageView.frame = contentView.bounds
        playButton.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        playButton.center = CGPoint(x: coverImageView.bounds.midX, y: coverImageView.bounds.midY)
    }

    /// 当前格是否正在播：需隐藏自带播放按钮，避免盖在 videoView 上。
    func updatePlaying(_ isPlaying: Bool) {
        playButton.isHidden = isPlaying
    }

    /// 响应播放按钮
    @objc private func playButtonClick(_ sender: UIButton) {
        playBlock?(sender)
    }
}
