//
//  ZHHCellularNetworkManager.swift
//  ZHHPlayer
//
//  Created by Aaron on 2025/7/22.
//  Copyright © 2025 桃色三岁. All rights reserved.
//
//  蜂窝制式识别；仅在 `ZHHNetworkPathMonitor` 串行队列内读取 CT API。
//

import Foundation
@preconcurrency import CoreTelephony

/// 蜂窝网络制式查询。
///
/// 职责：把 `CTTelephonyNetworkInfo` 映射为 `ZHHNetworkType` 的 2G~5G 细分。
/// 用法：仅由 `ZHHNetworkPathMonitor.update()` 在其串行队列内调用，勿跨线程直读。
final class ZHHCellularNetworkManager {

    /// 单例。
    static let shared = ZHHCellularNetworkManager()

    /// 系统蜂窝信息；非线程安全，读写必须落在 PathMonitor 队列。
    private let ctNetworkInfo = CTTelephonyNetworkInfo()
    /// 制式变化观察者；触发后回到 PathMonitor 队列重算类型。
    nonisolated(unsafe) private let observer: NSObjectProtocol?

    /// 私有初始化：监听制式变化并转发到 PathMonitor 队列。
    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: .CTServiceRadioAccessTechnologyDidChange,
            object: nil,
            queue: nil
        ) { _ in
            // CT 回调线程不确定，统一丢回 PathMonitor 串行队列再 update
            ZHHNetworkPathMonitor.shared.queue.async {
                ZHHNetworkPathMonitor.shared.update()
            }
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// 获取当前蜂窝明细类型（2G/3G/4G/5G）；无法细分时回落 `.cellular`。
    ///
    /// - Important: 须由 `ZHHNetworkPathMonitor` 在其内部串行队列中调用。
    /// - Returns: 细分后的 `ZHHNetworkType`
    func getCellularDatail() -> ZHHNetworkType {
        guard let id = ctNetworkInfo.dataServiceIdentifier else { return .cellular }
        guard let radioAccess = ctNetworkInfo.serviceCurrentRadioAccessTechnology?[id] else { return .cellular }

        // 5G（含 NSA）
        if radioAccess == CTRadioAccessTechnologyNRNSA || radioAccess == CTRadioAccessTechnologyNR {
            return .cellular5G
        }

        switch radioAccess {
        // 2G
        case CTRadioAccessTechnologyGPRS,
             CTRadioAccessTechnologyEdge,
             CTRadioAccessTechnologyCDMA1x:
            return .cellular2G

        // 3G
        case CTRadioAccessTechnologyWCDMA,
             CTRadioAccessTechnologyHSDPA,
             CTRadioAccessTechnologyHSUPA,
             CTRadioAccessTechnologyCDMAEVDORev0,
             CTRadioAccessTechnologyCDMAEVDORevA,
             CTRadioAccessTechnologyCDMAEVDORevB,
             CTRadioAccessTechnologyeHRPD:
            return .cellular3G

        // 4G LTE
        case CTRadioAccessTechnologyLTE:
            return .cellular4G

        // 未知制式按 4G 兜底，避免预加载误判为弱网档
        default:
            return .cellular4G
        }
    }

    /// `getCellularDatail()` 的拼写修正版本。
    func getCellularDetail() -> ZHHNetworkType {
        getCellularDatail()
    }
}
