//
//  DouyinHomeGridViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import SnapKit

/// 短视频网格入口（Example）：点格进 MediaScroll 竖滑页并定位播放。
///
/// 布局对齐 ZFCollectionViewListController：3 列竖向缩略图（宽 = 屏宽 / 3 - 10，高 = 宽 * 4 / 3），隐藏中心播放按钮。
final class DouyinHomeGridViewController: UIViewController {

    /// 媒资
    private let items = DemoMediaCatalog.items

    /// 网格
    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        let margin: CGFloat = 5
        layout.sectionInset = UIEdgeInsets(top: 10, left: margin, bottom: 10, right: margin)
        layout.minimumLineSpacing = 5
        layout.minimumInteritemSpacing = 5
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .white
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PlayerCollectionCell.self, forCellWithReuseIdentifier: PlayerCollectionCell.reuseIdentifier)
        return collectionView
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "点击跳转播放"
        view.backgroundColor = .white
        view.addSubview(collectionView)
        collectionView.snp.makeConstraints { make in make.edges.equalToSuperview() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // 3 列：宽度 = 页面宽 / 3 - 10，高度 4:3 竖图
        guard let layout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout else { return }
        let itemWidth = view.bounds.width / 3 - 10
        let size = CGSize(width: itemWidth, height: itemWidth * 4 / 3)
        if layout.itemSize != size { layout.itemSize = size }
    }

    override var shouldAutorotate: Bool { false }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}

// MARK: - UICollectionViewDataSource / UICollectionViewDelegate

extension DouyinHomeGridViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PlayerCollectionCell.reuseIdentifier, for: indexPath) as! PlayerCollectionCell
        cell.data = items[indexPath.item]
        cell.playButton.isHidden = true
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        // 网格进入竖滑：走 MediaScroll 参考实现
        let douyin = MediaScrollDouyinViewController()
        douyin.playTheIndex(indexPath.item)
        navigationController?.pushViewController(douyin, animated: true)
    }
}
