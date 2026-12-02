//
//  PlayerSectionHeaderView.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit

/// 场景列表 Cell
final class PlayerSceneCell: UITableViewCell {

    /// 复用标识
    static let reuseIdentifier = "PlayerSceneCell"

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .subtitle, reuseIdentifier: reuseIdentifier)
        accessoryType = .disclosureIndicator
        selectionStyle = .default
        textLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        detailTextLabel?.font = .systemFont(ofSize: 13)
        detailTextLabel?.textColor = .secondaryLabel
        detailTextLabel?.numberOfLines = 2
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 配置场景文案
    func configure(with item: PlayerDemoItem) {
        textLabel?.text = item.title
        detailTextLabel?.text = item.subtitle
    }
}
