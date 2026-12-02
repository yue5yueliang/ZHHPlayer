//
//  TableSmallFloatViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import SnapKit
import ZHHPlayer

/// 小窗播放列表（当前）。
///
/// 滑出屏幕后转入应用内小窗继续播放；数据延迟 1 秒模拟网络请求并显示菊花；
/// 右上角 Push 进入自动播放页，观察小窗与页面消失的联动。
final class TableSmallFloatViewController: BaseListPlayerViewController {

    // MARK: - 子视图

    /// 请求数据时的菊花
    private let activity: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .large)
        view.hidesWhenStopped = true
        return view
    }()

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "小窗播放"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Push", style: .plain, target: self, action: #selector(pushNewViewController))

        view.addSubview(activity)
        activity.snp.makeConstraints { make in make.center.equalToSuperview() }

        requestData()
    }

    override func willMove(toParent parent: UIViewController?) {
        super.willMove(toParent: parent)

        // 被 pop：停列表播放并收起小窗，避免残留在上一级页面
        if parent == nil {
            listPlayback.stop()
            smallFloatWindowManager.hide()
        }
    }

    // MARK: - 数据 / 播放配置

    /// 数据延迟到 `requestData` 加载，先保持空列表。
    override func loadData() {
        layouts = []
    }

    override func configureListPlayback() {
        listPlayback.autoPlayOnScrollEnd = true
        listPlayback.disappearPercent = 1
        listPlayback.outOfSightBehavior = .float
        listPlayback.smallFloatWindowManager = smallFloatWindowManager
        listPlayback.floatingContainer = view
    }

    /// 播完停止当前列表播放（含小窗态）。
    override func playerDidToEnd() {
        listPlayback.stop()
    }
}

// MARK: - 数据请求

private extension TableSmallFloatViewController {

    /// 模拟网络请求：1 秒后加载数据、刷新列表并播放可见的第一条。
    func requestData() {
        activity.startAnimating()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            self.activity.stopAnimating()
            self.layouts = DemoMediaCatalog.makeLayouts()
            self.tableView.reloadData()

            // 数据到位后找到可播放的 cell
            self.tableView.layoutIfNeeded()
            self.playShouldPlayCell()
        }
    }

    /// 右上角 Push：进入自动播放页，观察小窗与页面消失的联动。
    @objc func pushNewViewController() {
        navigationController?.pushViewController(TableAutoPlayViewController(), animated: true)
    }
}
