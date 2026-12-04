//
//  ZHHNetworkPathMonitor.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2025/7/21.
//  Copyright © 2025 桃色三岁. All rights reserved.
//
//  基于 NWPathMonitor 的网络类型监听（播放器全家桶统一网络能力）。
//

import Foundation
import Network

/// 网络类型（由系统 `NWPathMonitor` + 蜂窝制式识别得到）。
public enum ZHHNetworkType: String, Sendable {
    /// 无法识别或为 `other` 类型
    case unknown = "unknown"
    /// 当前网络不可用（`NWPath.status != .satisfied`）
    case offline = "offline"
    /// Wi-Fi
    case wifi = "wifi"
    /// 回环网络（本机）
    case loopback = "loopback"
    /// 有线网络
    case wiredEthernet = "wiredEthernet"
    /// 蜂窝网络（未细分制式）
    case cellular = "cellular"
    /// 蜂窝网络 2G
    case cellular2G = "cellular2G"
    /// 蜂窝网络 3G
    case cellular3G = "cellular3G"
    /// 蜂窝网络 4G
    case cellular4G = "cellular4G"
    /// 蜂窝网络 5G
    case cellular5G = "cellular5G"
}

/// 网络状态监听器。
///
/// 职责：持续监听系统路径变化，并在主线程抛出类型变更通知。
/// 用法：启动时调用 `setup()`；业务侧读 `currentNetworkType()` / `isAvailable()`，或订阅
/// `ZHHNetworkTypeDidChangedNotification`（`userInfo` 含 `oldValue` / `newValue`）。
///
/// - Note: 首次 `setup()` 后类型异步更新，过早读取可能得到 `.unknown`。
@objcMembers
public final class ZHHNetworkPathMonitor: NSObject, Sendable {

    /// 进程内单例；`setup()` 通过访问它完成启动。
    static let shared = ZHHNetworkPathMonitor()
    /// Path 更新与蜂窝查询共用的串行队列（CT API 非线程安全，必须落在此队列）。
    let queue = DispatchQueue(label: "com.ZHHPlayer.network.path")
    /// 用于 `assert` 校验「当前是否在 `queue` 上」。
    private let queueKey = DispatchSpecificKey<Void>()

    /// 系统路径监视器。
    private let monitor = NWPathMonitor()
    /// 最近一次路径快照；在 `queue` 内读写。
    nonisolated(unsafe) private var path: NWPath?

    /// 对外可见的网络类型；变更时在主线程发通知。
    nonisolated(unsafe) private var networkType: ZHHNetworkType = .unknown {
        didSet {
            // 同值不刷通知，避免无意义回调
            guard oldValue != networkType else { return }

            let newValue = networkType
            let userInfo = [
                "oldValue": oldValue.rawValue,
                "newValue": newValue.rawValue
            ]
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: .ZHHNetworkTypeDidChangedNotification,
                    object: nil,
                    userInfo: userInfo
                )
            }
        }
    }

    /// 私有初始化：绑定队列标记、启动 Path 监听并刷一次当前路径。
    private override init() {
        super.init()

        // 标记串行队列，供 `update()` assert
        queue.setSpecific(key: queueKey, value: ())

        // 路径变化 → 落盘 path → 重算类型
        monitor.pathUpdateHandler = { [weak self] newPath in
            self?.path = newPath
            self?.update()
        }
        monitor.start(queue: queue)
        path = monitor.currentPath
    }

    /// 根据 `NWPath` 与蜂窝制式刷新 `networkType`。
    ///
    /// - Important: 仅应在 `queue` 内调用。
    func update() {
        assert(DispatchQueue.getSpecific(key: queueKey) != nil)
        guard let path else { return }

        // 不可达优先
        guard path.status == .satisfied else {
            networkType = .offline
            return
        }

        // other：无法归类的接口
        if path.usesInterfaceType(.other) {
            networkType = .unknown
            return
        }

        // Wi-Fi
        if path.usesInterfaceType(.wifi) {
            networkType = .wifi
            return
        }

        // 本机回环
        if path.usesInterfaceType(.loopback) {
            networkType = .loopback
            return
        }

        // 有线以太网
        if path.usesInterfaceType(.wiredEthernet) {
            networkType = .wiredEthernet
            return
        }

        // 蜂窝：再交给 CT 细分 2G~5G
        if path.usesInterfaceType(.cellular) {
            networkType = ZHHCellularNetworkManager.shared.getCellularDatail()
            return
        }

        // 未命中任何已知接口
        networkType = .unknown
    }
}

public extension ZHHNetworkPathMonitor {

    /// 尽早调用以启动监听；仅访问单例，无额外副作用。
    static func setup() {
        _ = shared
    }

    /// 当前网络类型（在监控队列上同步读取，保证与 `update` 一致）。
    static func currentNetworkType() -> ZHHNetworkType {
        var type: ZHHNetworkType = .unknown
        shared.queue.sync {
            type = shared.networkType
        }
        return type
    }

    /// 网络是否可用（非 `.offline`）。
    static func isAvaliable() -> Bool {
        currentNetworkType() != .offline
    }

    /// `isAvaliable()` 的拼写修正版本，保留旧方法名以免调用方大改。
    static func isAvailable() -> Bool {
        isAvaliable()
    }
}

public extension Notification.Name {
    /// 网络类型更新通知；`userInfo` 含 `oldValue` / `newValue`（`ZHHNetworkType.rawValue`）。
    static let ZHHNetworkTypeDidChangedNotification = Notification.Name("ZHHNetworkTypeDidChangedNotification")
}
