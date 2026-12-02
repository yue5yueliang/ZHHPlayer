//
//  CollectionVerticalViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer
import SnapKit

/// UICollectionView 竖向自动播放，对齐 ZFCollectionViewController。
///
/// 差异点：每格为整行宽 16:9 封面 + 30pt 余量；滚动停止后自动播放最合适的格子；
/// 点击格子或封面按钮也可播放；播完自动滚动到屏幕中央播放下一格，最后一格播完则重播。
final class CollectionVerticalViewController: DemoDetailViewController {

    /// 媒资
    private let items = DemoMediaCatalog.items

    /// 控制层
    private let controlView = ZHHPlayerControlView()

    /// 列表
    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.sectionInset = UIEdgeInsets(top: 10, left: 5, bottom: 10, right: 5)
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
        title = "UICollectionView样式"
        view.backgroundColor = .white
        stopsPlayingCellOnDeinit = true
        updatesDisappearState = false
        view.addSubview(collectionView)
        collectionView.snp.makeConstraints { make in make.edges.equalToSuperview() }
        setupPlayer()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // 格子宽度随列表宽度变化，高度为 16:9 + 30
        guard let layout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout else { return }
        let width = view.bounds.width - layout.sectionInset.left - layout.sectionInset.right
        let size = CGSize(width: width, height: width * 9 / 16 + 30)
        if layout.itemSize != size { layout.itemSize = size }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        player.zhh_filterShouldPlayCellWhileScrolled { [weak self] indexPath in
            self?.playTheVideoAtIndexPath(indexPath, scrollAnimated: false)
        }
    }
}

// MARK: - 播放

private extension CollectionVerticalViewController {

    /// 创建播放器并配置回调
    func setupPlayer() {
        let manager = ZHHAVPlayerManager()
        player = ZHHPlayerController(scrollView: collectionView, playerManager: manager, containerViewTag: PlayerCollectionCell.playerContainerTag)
        player.controlView = controlView
        player.shouldAutoPlay = true

        // 播完：非最后一格滚到中间播放下一格，最后一格重播
        player.playerDidToEnd = { [weak self] _ in
            guard let self, let current = self.player.playingIndexPath else { return }
            if current.item < self.items.count - 1 {
                self.playTheVideoAtIndexPath(IndexPath(item: current.item + 1, section: 0), scrollAnimated: true)
            } else {
                self.player.currentPlayerManager.replay()
            }
        }

        // 滚动停止：播放最合适的格子
        player.zhh_scrollViewDidEndScrollingCallback = { [weak self] indexPath in
            self?.playTheVideoAtIndexPath(indexPath, scrollAnimated: false)
        }
    }

    /// 播放指定格子并设置标题 / 封面
    func playTheVideoAtIndexPath(_ indexPath: IndexPath, scrollAnimated: Bool) {
        guard items.indices.contains(indexPath.item) else { return }
        let data = items[indexPath.item]
        if scrollAnimated {
            player.playTheIndexPath(indexPath, assetURL: data.url, scrollPosition: .centeredVertically, animated: true)
        } else {
            player.playTheIndexPath(indexPath, assetURL: data.url)
        }
        controlView.showTitle(data.title, coverURLString: data.thumbnailURL, fullScreenMode: .landscape)
    }
}

// MARK: - UICollectionViewDataSource / UICollectionViewDelegate

extension CollectionVerticalViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PlayerCollectionCell.reuseIdentifier, for: indexPath) as! PlayerCollectionCell
        cell.data = items[indexPath.item]
        cell.playBlock = { [weak self] _ in self?.playTheVideoAtIndexPath(indexPath, scrollAnimated: false) }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        playTheVideoAtIndexPath(indexPath, scrollAnimated: false)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        DemoScrollForwarding.forwardScrollEvents(scrollView)
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        DemoScrollForwarding.forwardEndDecelerating(scrollView)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        DemoScrollForwarding.forwardEndDragging(scrollView, willDecelerate: decelerate)
    }

    func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {
        DemoScrollForwarding.forwardScrollToTop(scrollView)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        DemoScrollForwarding.forwardBeginDragging(scrollView)
    }
}
