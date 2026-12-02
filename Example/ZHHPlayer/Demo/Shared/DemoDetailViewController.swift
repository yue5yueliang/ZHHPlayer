//
//  DemoDetailViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit
import ZHHPlayer

/// 带播放器的详情页基类：统一前后台页消失标记、释放与禁止系统自动旋转。
///
/// 对齐 ZF 各 Demo：页面本身只允许竖屏，横屏全屏由库内独立 Window 承担，
/// 因此必须关闭 `shouldAutorotate`，否则导航栈会和全屏窗口争夺方向。
class DemoDetailViewController: UIViewController {

    /// 当前 Demo 播放器（子类赋值）
    var player: ZHHPlayerController!

    /// 列表模式是否在 deinit 时停播 cell
    var stopsPlayingCellOnDeinit = false

    /// 是否在 viewWillAppear / viewWillDisappear 中维护 `isViewControllerDisappear`
    /// （ZF 中 NotAutoPlay / SmallPlay / Normal / Custom / ScrollView 会设置，Auto / Light / WeChat / Mix 不设置）
    var updatesDisappearState = true

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if updatesDisappearState { player?.isViewControllerDisappear = false }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if updatesDisappearState { player?.isViewControllerDisappear = true }
    }

    override var shouldAutorotate: Bool { false }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override var prefersStatusBarHidden: Bool { player?.isStatusBarHidden ?? false }

    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .slide }

    deinit {
        if stopsPlayingCellOnDeinit {
            player?.stopCurrentPlayingCell()
        } else {
            player?.stop()
        }
    }
}
