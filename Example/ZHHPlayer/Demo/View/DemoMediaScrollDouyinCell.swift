//
//  DemoMediaScrollDouyinCell.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import SnapKit

/// MediaScroll 竖滑短视频 Cell：铺 Demo 内容层（侧栏 / 文案），不含进度与加载。
///
/// 播放器挂到 `playerContainer`（封面，tag=100）；「全屏观看」经 `delegate` 抛出。
final class DemoMediaScrollDouyinCell: ZHHMediaScrollViewCell {

    /// 复用标识
    static let reuseIdentifier = "DemoMediaScrollDouyinCell"

    /// 抖音内容（封面 / 标题 / 侧栏按钮）
    private let douyinView = DemoDouyinContentView()

    /// 「全屏观看」代理
    weak var rotationDelegate: DemoDouyinCellDelegate? {
        didSet { douyinView.delegate = rotationDelegate }
    }

    /// 媒资
    var data: PlayerMediaItem? {
        didSet { douyinView.data = data }
    }

    /// 播放器容器（封面）
    var playerContainer: UIView { douyinView.coverImageView }

    override func setupViews() {
        super.setupViews()
        backgroundColor = .black
        addSubview(douyinView)
        douyinView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        data = nil
        rotationDelegate = nil
    }
}
