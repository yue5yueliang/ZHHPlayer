//
//  BaseListPlayerViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 12/02/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  列表播放脚手架：保留 PlayerListCell / demo_feed 布局；播放链路用 Session + ListPlaybackManager。
//

import UIKit
import SnapKit
import ZHHPlayer

/// 列表播放基类（对齐旧 BaseTablePlayerViewController 的 UI 脚手架）。
///
/// 子类重写 `configureListPlayback()` / `configureCell` / `handlePlayTapped` / `playerDidToEnd` 等差异点。
class BaseListPlayerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, ListPlaybackDataSource {

    // MARK: - 数据

    /// 行布局
    var layouts: [DemoTableCellLayout] = []

    /// cell 是否白底普通样式
    var usesNormalCellStyle: Bool { true }

    /// 点击行是否处理（默认忽略详情，详情页未迁）
    var handlesRowSelect: Bool { false }

    // MARK: - 播放

    let session: PlayerSession
    lazy var host = PlayerHost(session: session)
    lazy var controlView = PlayerControlView(session: session)
    lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)
    lazy var smallFloatWindowManager = SmallFloatWindowManager(host: host)

    lazy var listPlayback: ListPlaybackManager = {
        let value = ListPlaybackManager(scrollView: tableView, session: session, host: host, dataSource: self)
        value.overlayView = controlView
        return value
    }()

    private var cancelSessionObservation: (() -> Void)?

    // MARK: - 列表

    private(set) lazy var tableView: UITableView = {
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
        tableView.register(DemoOtherCell.self, forCellReuseIdentifier: DemoOtherCell.reuseIdentifier)
        return tableView
    }()

    // MARK: - 初始化

    init(configuration: PlayerConfiguration = PlayerConfiguration()) {
        self.session = PlayerSession(engine: AVPlayerManager(), configuration: configuration)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        loadData()
        setupUI()
        setupPlayerChrome()
        configureListPlayback()
        cancelSessionObservation = session.observe { [weak self] event in
            guard let self, case let .stateChanged(state) = event else { return }
            self.syncCellPlayButtons()
            if case .ended = state {
                self.playerDidToEnd()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            listPlayback.stop()
            smallFloatWindowManager.hide()
            landscapeRotation.exit(animated: false)
        }
    }

    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    // MARK: - 子类可重写

    /// 加载列表数据
    func loadData() {
        layouts = DemoMediaCatalog.makeLayouts()
    }

    /// 配置 ListPlaybackManager 阈值 / 小窗等
    func configureListPlayback() {}

    /// 额外配置 cell
    func configureCell(_ cell: PlayerListCell, at indexPath: IndexPath) {}

    /// 点击封面 / 播放按钮
    func handlePlayTapped(at indexPath: IndexPath) {
        play(at: indexPath, scrollToTop: false)
    }

    /// 播完：默认停当前
    func playerDidToEnd() {
        listPlayback.stop()
    }

    /// 行数
    func numberOfRows() -> Int { layouts.count }

    /// 行 → 数据下标；非视频行返回 nil
    func layoutIndex(for indexPath: IndexPath) -> Int? {
        layouts.indices.contains(indexPath.row) ? indexPath.row : nil
    }

    /// 构造 cell
    func makeCell(for tableView: UITableView, at indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: PlayerListCell.reuseIdentifier, for: indexPath) as! PlayerListCell
        if let index = layoutIndex(for: indexPath) {
            cell.layout = layouts[index]
        }
        if usesNormalCellStyle { cell.setNormalMode() }
        cell.onPlayTapped = { [weak self] in self?.handlePlayTapped(at: indexPath) }
        cell.updatePlaying(isPlayingCell(at: indexPath))
        configureCell(cell, at: indexPath)
        return cell
    }

    /// 当前行是否为正在播放的挂载行。
    func isPlayingCell(at indexPath: IndexPath) -> Bool {
        listPlayback.playingIndexPath == indexPath && session.state.isActivelyPlaying
    }

    /// 同步可见 Cell 中心播放按钮显隐（Host 把 videoView 沉底，按钮需手动藏）。
    func syncCellPlayButtons() {
        for cell in tableView.visibleCells {
            guard let listCell = cell as? PlayerListCell,
                  let indexPath = tableView.indexPath(for: listCell) else { continue }
            listCell.updatePlaying(isPlayingCell(at: indexPath))
        }
    }

    /// 行高
    func height(forRowAt indexPath: IndexPath) -> CGFloat {
        guard let index = layoutIndex(for: indexPath) else { return 44 }
        return layouts[index].height
    }

    /// 点行
    func didSelect(rowAt indexPath: IndexPath) {}

    /// 滚动结束自动播候选（若开启）
    func playShouldPlayCell() {
        listPlayback.scrollViewDidEndScrolling()
    }

    /// 起播指定行
    func play(at indexPath: IndexPath, scrollToTop: Bool) {
        guard layoutIndex(for: indexPath) != nil else { return }
        if scrollToTop {
            tableView.scrollToRow(at: indexPath, at: .top, animated: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.startPlayback(at: indexPath)
            }
        } else {
            startPlayback(at: indexPath)
        }
    }

    // MARK: - ListPlaybackDataSource

    func listPlaybackManager(_ manager: ListPlaybackManager, mediaAt indexPath: IndexPath) -> PlayerMedia? {
        guard let index = layoutIndex(for: indexPath) else { return nil }
        let data = layouts[index].data
        return PlayerMedia(url: data.url, title: data.title)
    }

    func listPlaybackManager(_ manager: ListPlaybackManager, containerAt indexPath: IndexPath) -> UIView? {
        guard layoutIndex(for: indexPath) != nil else { return nil }
        return (tableView.cellForRow(at: indexPath) as? PlayerListCell)?.coverImageView
    }

    // MARK: - UITableView

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { numberOfRows() }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        makeCell(for: tableView, at: indexPath)
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        height(forRowAt: indexPath)
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        didSelect(rowAt: indexPath)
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

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        listPlayback.scrollViewDidEndScrolling()
    }
}

// MARK: - 私有

private extension BaseListPlayerViewController {
    func setupUI() {
        view.addSubview(tableView)
        tableView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            make.leading.trailing.bottom.equalToSuperview()
        }
    }

    func setupPlayerChrome() {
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
    }

    func startPlayback(at indexPath: IndexPath) {
        guard let index = layoutIndex(for: indexPath) else { return }
        let data = layouts[index].data
        controlView.setTitle(data.title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: data.thumbnailURL)
        listPlayback.play(at: indexPath)
        session.play()
        syncCellPlayButtons()
    }
}
