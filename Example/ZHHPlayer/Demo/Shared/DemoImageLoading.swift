//
//  DemoImageLoading.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 12/02/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  Demo 侧远程图加载封装：统一走 Kingfisher，库内不负责下图。
//

import UIKit
import Kingfisher

/// Demo 远程图加载。
enum DemoImageLoading {
    /// 给 `UIImageView` 设置远程封面 / 头像。
    ///
    /// - Parameters:
    ///   - imageView: 目标视图
    ///   - urlString: 图片地址；非法或空则只显示占位图
    ///   - placeholder: 占位图
    @MainActor
    static func setImage(_ imageView: UIImageView, urlString: String?, placeholder: UIImage? = UIImage(named: "loading_bgView")) {
        guard let urlString, let url = URL(string: urlString), !urlString.isEmpty else {
            imageView.kf.cancelDownloadTask()
            imageView.image = placeholder
            return
        }
        imageView.kf.setImage(with: url, placeholder: placeholder)
    }
}
