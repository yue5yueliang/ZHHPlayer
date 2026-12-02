//
//  ZHHMediaScrollViewCell.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

/// 可复用的媒体 Cell 基类（类似 UITableViewCell 的复用机制）
///
/// 职责：承载单页内容；尺寸由 `ZHHMediaScrollView.layoutSubviews` 按槽位写入，初始化不依赖屏幕 bounds。
/// 用法：子类重写 `setupViews()` / `prepareForReuse()`，经 `register` + `dequeueReusableCell` 接入。
open class ZHHMediaScrollViewCell: UIView {

    // MARK: - 公开属性

    /// 复用标识符（只读）
    public private(set) var reuseIdentifier: String = ""

    // MARK: - 初始化

    /// 使用复用标识符初始化
    /// - Parameter reuseIdentifier: 复用标识
    public required init(reuseIdentifier: String) {
        self.reuseIdentifier = reuseIdentifier
        super.init(frame: .zero)
        setupViews()
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupViews()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }

    // MARK: - 子类重写点

    /// 子类可重写以进行自定义视图配置
    open func setupViews() {
        // 子类实现
    }

    /// 准备复用时调用，子类重写时必须调用 super
    open func prepareForReuse() {
        // 子类实现：重置状态，清理数据
    }

    // MARK: - 内部

    /// 设置复用标识符（从 Nib 加载时可能需要）
    func setReuseIdentifier(_ identifier: String) {
        self.reuseIdentifier = identifier
    }
}
