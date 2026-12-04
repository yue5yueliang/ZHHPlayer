//
//  PlayerPreloadNetworkProviding.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 12/4/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  预加载网络档位：协议可注入；默认实现基于库内 `ZHHNetworkPathMonitor`。
//

import Foundation

/// 向预加载池提供网络档位。
///
/// 职责：把细粒度网络类型收敛为预加载用的档位（影响窗口条数 / 缓冲秒数 / 并发）。
/// 用法：默认用 `PlayerPreloadNetworkPathProvider`；特殊策略可自实现后 `pool.updateNetworkProvider`。
public protocol PlayerPreloadNetworkProviding: AnyObject {
    /// 当前档位。
    var currentTier: PlayerNetworkTier { get }
    /// 档位变化回调（须在主线程触发）。
    var onTierChanged: ((PlayerNetworkTier) -> Void)? { get set }
}

/// 基于 `ZHHNetworkPathMonitor` 的默认档位提供方。
public final class PlayerPreloadNetworkPathProvider: PlayerPreloadNetworkProviding {

    // MARK: - 对外

    /// 当前预加载档位。
    public private(set) var currentTier: PlayerNetworkTier = .unknown
    /// 档位变化（主线程）。
    public var onTierChanged: ((PlayerNetworkTier) -> Void)?

    // MARK: - 私有

    /// 网络类型通知观察者。
    private var observer: NSObjectProtocol?

    // MARK: - 初始化

    /// 启动库内网络监控并订阅类型变化，映射为预加载档位。
    public init() {
        // 确保 Monitor 已跑起来
        ZHHNetworkPathMonitor.setup()
        currentTier = Self.map(ZHHNetworkPathMonitor.currentNetworkType())

        // 类型变化 → 映射档位 → 回调池收敛窗口
        observer = NotificationCenter.default.addObserver(
            forName: .ZHHNetworkTypeDidChangedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?["newValue"] as? String,
                  let type = ZHHNetworkType(rawValue: raw) else { return }
            let tier = Self.map(type)
            guard let self, self.currentTier != tier else { return }
            self.currentTier = tier
            self.onTierChanged?(tier)
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - 映射

    /// 将细粒度网络类型映射为预加载档位。
    ///
    /// - Parameter type: `ZHHNetworkPathMonitor` 当前类型
    /// - Returns: 预加载用的 `PlayerNetworkTier`
    public static func map(_ type: ZHHNetworkType) -> PlayerNetworkTier {
        switch type {
        case .wifi, .wiredEthernet, .loopback:
            return .wifi
        case .cellular4G, .cellular5G, .cellular:
            return .goodCellular
        case .cellular2G, .cellular3G:
            return .poorCellular
        case .offline:
            return .offline
        case .unknown:
            return .unknown
        }
    }
}
