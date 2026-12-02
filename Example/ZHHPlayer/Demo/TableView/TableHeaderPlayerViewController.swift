//
//  TableHeaderPlayerViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  HeaderView 样式：UI 对齐旧版；播放链路为（不走 BaseTablePlayerViewController）。
//

import UIKit
import SnapKit
import ZHHPlayer

/// HeaderView 样式，对齐 ZFTableHeaderViewController。
///
/// 差异点：播放器容器是表头里的封面（不是 cell），列表行只是文字 cell「点击播放第 N 个视频」；
/// 点击行切换表头里的视频；向上滑过表头后播放器进入右下角小窗继续播放，滑回表头自动回到容器。
final class TableHeaderPlayerViewController: UIViewController {

    // MARK: - 数据

    private let layouts = DemoMediaCatalog.makeLayouts()

    // MARK: - UI

    /// 表头
    private let headerView = DemoTableHeaderView()

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.separatorStyle = .none
        tableView.rowHeight = 100
        tableView.estimatedRowHeight = 0
        tableView.estimatedSectionHeaderHeight = 0
        tableView.estimatedSectionFooterHeight = 0
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.backgroundColor = .white
        tableView.register(DemoOtherCell.self, forCellReuseIdentifier: DemoOtherCell.reuseIdentifier)
        return tableView
    }()

    // MARK: - 播放

    private let session = PlayerSession(engine: AVPlayerManager())
    private lazy var host = PlayerHost(session: session)
    private lazy var controlView = PlayerControlView(session: session)
    private lazy var landscapeRotation = LandscapeRotationManager(host: host, presentingViewController: self)
    private lazy var smallFloatWindowManager = SmallFloatWindowManager(host: host)

    private var cancelObservation: (() -> Void)?

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "HeaderView样式"
        view.backgroundColor = .white
        setupUI()
        setupPlayer()

        // 与旧版一致：默认播放第一条
        playTheIndex(0)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            if landscapeRotation.isFullscreen {
                landscapeRotation.exit(animated: false)
            }
            smallFloatWindowManager.hide()
            session.stop()
        }
    }

    deinit {
        cancelObservation?()
    }

    override var shouldAutorotate: Bool { false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}

// MARK: - 搭建

private extension TableHeaderPlayerViewController {

    /// 添加表与表头
    func setupUI() {
        view.addSubview(tableView)
        tableView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            make.leading.trailing.bottom.equalToSuperview()
        }

        // 表头 16:9
        let width = view.bounds.width > 0 ? view.bounds.width : UIScreen.main.bounds.width
        headerView.frame = CGRect(x: 0, y: 0, width: width, height: width * 9 / 16)
        tableView.tableHeaderView = headerView
        headerView.playCallback = { [weak self] in self?.playTheIndex(0) }
    }

    /// 接线全屏 / 小窗 / 播完
    func setupPlayer() {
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

        smallFloatWindowManager.onVisibilityChanged = { [weak self] visible in
            guard let self, !visible else { return }
            self.attachOverlay(to: self.headerView.coverImageView)
        }

        cancelObservation = session.observe { [weak self] event in
            guard let self, case let .stateChanged(state) = event, case .ended = state else { return }
            self.session.stop()
        }
    }

    /// 播放第 index 条：设置地址与标题，再按滚动位置决定挂在表头还是小窗
    func playTheIndex(_ index: Int) {
        guard layouts.indices.contains(index) else { return }
        let data = layouts[index].data
        let media = PlayerMedia(url: data.url, title: data.title)
        controlView.setTitle(data.title)
        DemoImageLoading.setImage(controlView.coverImageView, urlString: data.thumbnailURL)

        if tableView.contentOffset.y > headerView.frame.height {
            if smallFloatWindowManager.isVisible {
                session.load(media)
                session.play()
            } else {
                host.attach(to: headerView.coverImageView)
                attachOverlay(to: headerView.coverImageView)
                session.load(media)
                session.play()
                let screen = UIScreen.main.bounds
                let width = screen.width / 2
                let height = width * 9 / 16
                smallFloatWindowManager.show(in: view, size: CGSize(width: width, height: height), margin: 20)
                if let floatContainer = host.containerView {
                    attachOverlay(to: floatContainer)
                }
            }
        } else {
            if smallFloatWindowManager.isVisible {
                smallFloatWindowManager.hide(attachTo: headerView.coverImageView)
            } else {
                host.attach(to: headerView.coverImageView)
            }
            attachOverlay(to: headerView.coverImageView)
            session.load(media)
            session.play()
        }
    }

    /// 将控制层铺满容器
    func attachOverlay(to container: UIView) {
        controlView.removeFromSuperview()
        controlView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(controlView)
        NSLayoutConstraint.activate([
            controlView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            controlView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            controlView.topAnchor.constraint(equalTo: container.topAnchor),
            controlView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }

    /// 滑过表头进小窗；滑回表头迁回
    func updateFloatForScroll() {
        guard !landscapeRotation.isFullscreen else { return }
        let pastHeader = tableView.contentOffset.y > headerView.frame.height

        if pastHeader {
            guard !smallFloatWindowManager.isVisible else { return }
            let screen = UIScreen.main.bounds
            let width = screen.width / 2
            let height = width * 9 / 16
            smallFloatWindowManager.show(in: view, size: CGSize(width: width, height: height), margin: 20)
            if let floatContainer = host.containerView {
                attachOverlay(to: floatContainer)
            }
        } else if smallFloatWindowManager.isVisible {
            smallFloatWindowManager.hide(attachTo: headerView.coverImageView)
            attachOverlay(to: headerView.coverImageView)
        }
    }
}

// MARK: - UITableViewDataSource / UITableViewDelegate

extension TableHeaderPlayerViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        layouts.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: DemoOtherCell.reuseIdentifier, for: indexPath) as! DemoOtherCell
        cell.configure(title: "点击播放第\(indexPath.row + 1)个视频")
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        playTheIndex(indexPath.row)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateFloatForScroll()
    }
}
