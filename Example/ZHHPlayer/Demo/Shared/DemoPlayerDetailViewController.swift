//
//  DemoPlayerDetailViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// 列表详情页，移植自 ZFPlayerDetailViewController。
///
/// 职责：接收列表页的同一个 `ZHHPlayerController`，把播放视图挂到本页顶部 16:9 容器继续播放；
/// 页面被 pop（`didMove(toParent: nil)`）时通过 `detailPopCallback` 让列表页把播放视图挂回 cell。
/// 用法：`push` 前设置 `detailPopCallback` / `detailPlayCallback`，后者在点击播放按钮时让列表页恢复播放。
final class DemoPlayerDetailViewController: UIViewController {

    /// 与列表页共享的播放器
    private let player: ZHHPlayerController

    /// 返回列表时的回调，列表页在此调用 `addPlayerViewToCell()`
    var detailPopCallback: (() -> Void)?

    /// 点击播放按钮的回调，列表页在此重新播放对应行
    var detailPlayCallback: (() -> Void)?

    /// 顶部 16:9 视频容器
    private let containerView: UIImageView = {
        let imageView = UIImageView()
        imageView.isUserInteractionEnabled = true
        imageView.setImage(withURLString: DemoMediaCatalog.videoCover, placeholder: ZHHUtilities.image(with: UIColor(white: 0.86, alpha: 1), size: CGSize(width: 1, height: 1)))
        return imageView
    }()

    /// 容器中央的播放按钮：播放器被移走或停止后用来重新播放
    private let playButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "icon_video_play"), for: .normal)
        return button
    }()

    /// 构造时注入共享的播放器
    init(player: ZHHPlayerController) {
        self.player = player
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "详情"
        view.backgroundColor = .white
        view.addSubview(containerView)
        containerView.addSubview(playButton)
        playButton.addTarget(self, action: #selector(playClick), for: .touchUpInside)

        // 把列表里正在播放的播放视图换到详情页容器
        player.addPlayerViewToContainerView(containerView)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let navBarMaxY = navigationController?.navigationBar.frame.maxY ?? 0
        let width = view.bounds.width
        containerView.frame = CGRect(x: 0, y: navBarMaxY, width: width, height: width * 9 / 16)
        playButton.frame = CGRect(x: (containerView.bounds.width - 44) / 2, y: (containerView.bounds.height - 44) / 2, width: 44, height: 44)
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)

        // 被 pop 出栈：把播放器还给列表 cell
        if parent == nil { detailPopCallback?() }
    }

    /// 播放按钮：让列表重新开始播放，再把视图挂到本页容器
    @objc private func playClick() {
        detailPlayCallback?()
        player.addPlayerViewToContainerView(containerView)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { player.isFullScreen ? .lightContent : .default }

    override var prefersStatusBarHidden: Bool { false }

    override var shouldAutorotate: Bool { false }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}
