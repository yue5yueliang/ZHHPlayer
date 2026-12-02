//
//  ShortVideoDemoViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import SnapKit

/// 短视频 Demo 入口：只演示「内核 + Demo UI」，不接库默认长视频控制壳。
///
/// 仅保留 MediaScroll 竖滑与网格进入（Table / Collection 分页对照已移除）。
final class ShortVideoDemoViewController: UIViewController {

    /// 入口条目
    private struct Entry {
        let title: String
        let detail: String
        let action: () -> UIViewController
    }

    /// 可选形态
    private lazy var entries: [Entry] = [
        Entry(title: "竖滑（MediaScroll）", detail: "三槽复用 + didEndScrollingTo 挂播放器", action: {
            let vc = MediaScrollDouyinViewController()
            vc.playTheIndex(0)
            return vc
        }),
        Entry(title: "从网格进入", detail: "个人主页三列封面 → MediaScroll 竖滑定位", action: {
            DouyinHomeGridViewController()
        })
    ]

    /// 列表
    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        return tableView
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "短视频"
        view.backgroundColor = .systemBackground
        view.addSubview(tableView)
        tableView.snp.makeConstraints { make in make.edges.equalToSuperview() }
    }
}

// MARK: - UITableViewDataSource / Delegate

extension ShortVideoDemoViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        entries.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "竖滑统一走 MediaScroll；横滑短视频待 MediaScroll 支持后再补"
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        let entry = entries[indexPath.row]
        var config = cell.defaultContentConfiguration()
        config.text = entry.title
        config.secondaryText = entry.detail
        config.textProperties.font = .systemFont(ofSize: 16, weight: .semibold)
        config.secondaryTextProperties.color = .secondaryLabel
        config.secondaryTextProperties.numberOfLines = 2
        cell.contentConfiguration = config
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let destination = entries[indexPath.row].action()
        destination.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(destination, animated: true)
    }
}
