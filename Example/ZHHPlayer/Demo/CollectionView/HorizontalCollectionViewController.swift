//
//  HorizontalCollectionViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  横向分页 CollectionView：UI 对齐旧版；播放链路换成 ListPlaybackManager。
//

import UIKit
import ZHHPlayer

/// 横向分页 UICollectionView，对齐 ZFHorizontalCollectionViewController。
///
/// 差异点：单行 16:9 横向分页居中显示；竖屏时禁用滑动手势避免和横向翻页冲突，全屏后再恢复；
/// 离开页面才停止（消失 1.0），播完重播。
final class HorizontalCollectionViewController: UIViewController, ListPlaybackDataSource {

    // MARK: - 媒资

    private let items = DemoMediaCatalog.items

    // MARK: - UI

    /// 提示文案
    private let markLabel: UILabel = {
        let label = UILabel()
        label.text = "请横向滚动"
        label.textAlignment = .center
        return label
    }()

    /// 列表
    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.sectionInset = .zero
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.scrollDirection = .horizontal
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .white
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.isPagingEnabled = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.register(PlayerCollectionCell.self, forCellWithReuseIdentifier: PlayerCollectionCell.reuseIdentifier)
        return collectionView
    }()

    // MARK: - 播放

    private let session = PlayerSession(engine: AVPlayerManager())
    private lazy var host = PlayerHost(session: session)
    private lazy var controlView = PlayerControlView(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)
    private lazy var listPlayback: ListPlaybackManager = {
        let value = ListPlaybackManager(scrollView: collectionView, session: session, host: host, dataSource: self)
        value.autoPlayOnScrollEnd = true
        value.outOfSightBehavior = .stop
        value.disappearPercent = 1.0
        value.overlayView = controlView
        return value
    }()

    private var cancelObservation: (() -> Void)?

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "横向滚动CollectionView"
        view.backgroundColor = .white
        view.addSubview(markLabel)
        view.addSubview(collectionView)
        setupPlayer()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // 单行 16:9 居中
        let width = view.bounds.width
        let height = width * 9 / 16
        collectionView.frame = CGRect(x: 0, y: 0, width: width, height: height)
        collectionView.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        markLabel.frame = CGRect(x: 0, y: collectionView.frame.minY - 50, width: 100, height: 20)
        markLabel.center.x = view.bounds.midX

        if let layout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout, layout.itemSize != collectionView.bounds.size {
            layout.itemSize = collectionView.bounds.size
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        listPlayback.scrollViewDidEndScrolling()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            if landscapeRotation.isFullscreen {
                landscapeRotation.exit(animated: false)
            }
            listPlayback.stop()
        }
    }

    deinit {
        cancelObservation?()
    }

    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}

// MARK: - 播放

private extension HorizontalCollectionViewController {

    /// 创建播放器并配置回调
    func setupPlayer() {
        landscapeRotation.overlayView = controlView
        controlView.onFullscreenTap = { [weak self] in self?.landscapeRotation.enter() }
        controlView.onExitFullscreenTap = { [weak self] in self?.landscapeRotation.exit() }
        controlView.onLockTap = { [weak self] locked in self?.landscapeRotation.updateLockedScreen(locked) }

        // 竖屏时禁用滑动手势，避免与横向翻页冲突；全屏后恢复
        controlView.gestureManager.gestureControl.disablePanMovingDirection = .all
        landscapeRotation.onFullscreenChanged = { [weak self] isFullscreen in
            guard let self else { return }
            self.controlView.updateFullscreenMode(isFullscreen)
            self.controlView.gestureManager.gestureControl.disablePanMovingDirection = isFullscreen ? .none : .all
        }
        landscapeRotation.onLockChanged = { [weak self] locked in
            self?.controlView.updateLockedScreen(locked)
        }

        // 状态变化同步播放按钮；播完重播
        cancelObservation = session.observe { [weak self] event in
            guard let self, case let .stateChanged(state) = event else { return }
            self.syncCellPlayButtons()
            if case .ended = state {
                self.session.replay()
            }
        }
    }

    /// 播放指定格子并设置标题
    func playTheVideoAtIndexPath(_ indexPath: IndexPath) {
        guard items.indices.contains(indexPath.item) else { return }
        controlView.setTitle(items[indexPath.item].title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: items[indexPath.item].thumbnailURL)
        listPlayback.play(at: indexPath)
        session.play()
        syncCellPlayButtons()
    }

    /// Host 把 videoView 沉底，需隐藏当前格自带播放按钮。
    func syncCellPlayButtons() {
        let playing = listPlayback.playingIndexPath
        for cell in collectionView.visibleCells {
            guard let videoCell = cell as? PlayerCollectionCell,
                  let indexPath = collectionView.indexPath(for: videoCell) else { continue }
            videoCell.updatePlaying(playing == indexPath && session.state.isActivelyPlaying)
        }
    }
}

// MARK: - ListPlaybackDataSource

extension HorizontalCollectionViewController {

    func listPlaybackManager(_ manager: ListPlaybackManager, mediaAt indexPath: IndexPath) -> PlayerMedia? {
        guard items.indices.contains(indexPath.item) else { return nil }
        let data = items[indexPath.item]
        return PlayerMedia(url: data.url, title: data.title)
    }

    func listPlaybackManager(_ manager: ListPlaybackManager, containerAt indexPath: IndexPath) -> UIView? {
        (collectionView.cellForItem(at: indexPath) as? PlayerCollectionCell)?.coverImageView
    }
}

// MARK: - UICollectionViewDataSource / UICollectionViewDelegate

extension HorizontalCollectionViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PlayerCollectionCell.reuseIdentifier, for: indexPath) as! PlayerCollectionCell
        cell.data = items[indexPath.item]
        cell.playBlock = { [weak self] _ in self?.playTheVideoAtIndexPath(indexPath) }
        cell.updatePlaying(listPlayback.playingIndexPath == indexPath && session.state.isActivelyPlaying)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        playTheVideoAtIndexPath(indexPath)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        listPlayback.scrollViewDidScroll()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        listPlayback.scrollViewDidEndScrolling()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { listPlayback.scrollViewDidEndScrolling() }
    }
}
