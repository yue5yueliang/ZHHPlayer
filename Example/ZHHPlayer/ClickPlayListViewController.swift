//
//  ClickPlayListViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  点击播放列表：界面与数据对齐 TableClickPlayViewController（UITableView + PlayerListCell），
//  播放链路为（PlayerSession / ListPlaybackManager / PlayerControlView）。
//

import UIKit
import SnapKit
import ZHHPlayer

/// 点击播放列表页。
///
/// 与旧 `TableClickPlayViewController` 一致：不自动播、点封面起播、滚到顶部再播、整行滑出停、播完停。
final class ClickPlayListViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, ListPlaybackDataSource {

    // MARK: - 数据（与 BaseTablePlayerViewController 同源）

    /// 行布局（高度与 frame）
    private var layouts: [DemoTableCellLayout] = []

    /// 滚动到顶部后再起播的目标行
    private var pendingPlayIndexPath: IndexPath?

    // MARK: - 播放

    private let session = PlayerSession(engine: AVPlayerManager())
    private lazy var host = PlayerHost(session: session)
    private lazy var controlView = PlayerControlView(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)
    private lazy var listPlayback: ListPlaybackManager = {
        let value = ListPlaybackManager(scrollView: tableView, session: session, host: host, dataSource: self)
        // 对齐旧：不自动播；整 cell 离开屏幕才停
        value.autoPlayOnScrollEnd = false
        value.outOfSightBehavior = .stop
        value.disappearPercent = 1
        value.overlayView = controlView
        return value
    }()

    private var cancelSessionObservation: (() -> Void)?

    // MARK: - 列表 UI（对齐 BaseTablePlayerViewController）

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.separatorStyle = .none
        tableView.estimatedRowHeight = 0
        tableView.estimatedSectionHeaderHeight = 0
        tableView.estimatedSectionFooterHeight = 0
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.backgroundColor = .white
        tableView.register(PlayerListCell.self, forCellReuseIdentifier: PlayerListCell.reuseIdentifier)
        return tableView
    }()

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "点击播放"
        view.backgroundColor = .white
        layouts = DemoMediaCatalog.makeLayouts()

        view.addSubview(tableView)
        tableView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            make.leading.trailing.bottom.equalToSuperview()
        }

        // 全屏控制栏迁移
        landscapeRotation.overlayView = controlView
        controlView.onFullscreenTap = { [weak self] in self?.landscapeRotation.enter() }
        controlView.onExitFullscreenTap = { [weak self] in self?.landscapeRotation.exit() }
        controlView.onLockTap = { [weak self] locked in self?.landscapeRotation.updateLockedScreen(locked) }
        landscapeRotation.onFullscreenChanged = { [weak self] isFullscreen in
            self?.controlView.updateFullscreenMode(isFullscreen)
        }
        landscapeRotation.onLockChanged = { [weak self] locked in
            self?.controlView.updateLockedScreen(locked)
        }

        // 状态变化时同步 Cell 播放按钮；播完停当前 cell
        cancelSessionObservation = session.observe { [weak self] event in
            guard let self, case let .stateChanged(state) = event else { return }
            self.syncCellPlayButtons()
            if case .ended = state {
                self.listPlayback.stop()
                self.syncCellPlayButtons()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            listPlayback.stop()
            landscapeRotation.exit(animated: false)
        }
    }

    // MARK: - UITableView

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { layouts.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: PlayerListCell.reuseIdentifier, for: indexPath) as! PlayerListCell
        cell.layout = layouts[indexPath.row]
        cell.setNormalMode()
        cell.onPlayTapped = { [weak self] in self?.handlePlayTapped(at: indexPath) }
        cell.updatePlaying(listPlayback.playingIndexPath == indexPath && session.state.isActivelyPlaying)
        return cell
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        layouts[indexPath.row].height
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        // 旧页会推共享播放器详情；详情页尚未迁移，点击行暂不起播（只走封面按钮）
    }

    // MARK: - 滚动转发

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        listPlayback.scrollViewDidScroll()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        listPlayback.scrollViewDidEndScrolling()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { listPlayback.scrollViewDidEndScrolling() }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        // 点击播：滚到顶部动画结束后再起播
        if let indexPath = pendingPlayIndexPath {
            pendingPlayIndexPath = nil
            play(at: indexPath)
        }
        listPlayback.scrollViewDidEndScrolling()
    }

    // MARK: - ListPlaybackDataSource

    func listPlaybackManager(_ manager: ListPlaybackManager, mediaAt indexPath: IndexPath) -> PlayerMedia? {
        guard layouts.indices.contains(indexPath.row) else { return nil }
        let data = layouts[indexPath.row].data
        return PlayerMedia(url: data.url, title: data.title)
    }

    func listPlaybackManager(_ manager: ListPlaybackManager, containerAt indexPath: IndexPath) -> UIView? {
        (tableView.cellForRow(at: indexPath) as? PlayerListCell)?.coverImageView
    }

    // MARK: - 私有

    /// 点击封面：先滚到顶部再播（对齐旧 playTheVideoAtIndexPath(..., scrollPosition: .top)）
    private func handlePlayTapped(at indexPath: IndexPath) {
        pendingPlayIndexPath = indexPath
        tableView.scrollToRow(at: indexPath, at: .top, animated: true)

        // 已在顶部时系统可能不回调 DidEndScrollingAnimation，补一次
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pendingPlayIndexPath == indexPath else { return }
            let visible = self.tableView.indexPathsForVisibleRows?.contains(indexPath) == true
            let rect = self.tableView.rectForRow(at: indexPath)
            let alreadyTop = abs(self.tableView.contentOffset.y - rect.origin.y) < 1
            if visible && alreadyTop {
                self.pendingPlayIndexPath = nil
                self.play(at: indexPath)
            }
        }
    }

    /// 挂载并起播指定行
    private func play(at indexPath: IndexPath) {
        guard layouts.indices.contains(indexPath.row) else { return }
        let data = layouts[indexPath.row].data
        controlView.setTitle(data.title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: data.thumbnailURL)
        listPlayback.play(at: indexPath)
        session.play()
        syncCellPlayButtons()
    }

    /// Host 把 videoView 沉底，需隐藏当前行 Cell 自带的中心播放按钮。
    private func syncCellPlayButtons() {
        let playing = listPlayback.playingIndexPath
        for cell in tableView.visibleCells {
            guard let listCell = cell as? PlayerListCell,
                  let indexPath = tableView.indexPath(for: listCell) else { continue }
            listCell.updatePlaying(playing == indexPath && session.state.isActivelyPlaying)
        }
    }
}
