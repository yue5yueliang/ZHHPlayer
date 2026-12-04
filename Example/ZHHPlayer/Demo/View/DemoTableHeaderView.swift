//
//  DemoTableHeaderView.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit

/// 列表头部视频视图，移植自 ZFTableHeaderView。
///
/// 职责：铺满整个头部的封面（同时是播放器容器）+ 居中播放按钮。
/// 用法：赋给 `tableView.tableHeaderView` 并设置 frame；`playCallback` 回调播放按钮点击。
final class DemoTableHeaderView: UIView {

    /// 播放按钮点击回调
    var playCallback: (() -> Void)?

    /// 封面，同时是播放器容器
    let coverImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.tag = PlayerListCell.playerContainerTag
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.image = UIImage(named: "loading_bgView")
        return imageView
    }()

    /// 居中播放按钮
    private let playButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "icon_video_play"), for: .normal)
        return button
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        addSubview(coverImageView)
        coverImageView.addSubview(playButton)
        playButton.addTarget(self, action: #selector(playButtonClick), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        coverImageView.frame = bounds
        playButton.frame = CGRect(x: (coverImageView.bounds.width - 44) / 2, y: (coverImageView.bounds.height - 44) / 2, width: 44, height: 44)
    }

    /// 响应播放按钮
    @objc private func playButtonClick() {
        playCallback?()
    }
}
