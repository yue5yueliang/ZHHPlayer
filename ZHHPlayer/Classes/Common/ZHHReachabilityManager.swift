//
//  ZHHReachabilityManager.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  基于 SCNetworkReachability 的网络可达性监听与状态查询。
//
import Foundation
import SystemConfiguration
import CoreTelephony

// MARK: - 网络状态

/// 网络可达性状态
@objc(ZHHReachabilityStatus)
public enum ZHHReachabilityStatus: Int {
    /// 未知
    case unknown = -1
    /// 不可达
    case notReachable = 0
    /// Wi-Fi
    case reachableViaWiFi = 1
    /// 2G
    case reachableVia2G = 2
    /// 3G
    case reachableVia3G = 3
    /// 4G
    case reachableVia4G = 4
    /// 5G
    case reachableVia5G = 5
}

/// 返回网络状态的本地化描述
///
/// - Parameter status: 网络状态
public func ZHHStringFromNetworkReachabilityStatus(_ status: ZHHReachabilityStatus) -> String {
    switch status {
    case .notReachable: return NSLocalizedString("Not Reachable", tableName: "ZHHPlayer", comment: "")
    case .reachableViaWiFi: return NSLocalizedString("Reachable via WiFi", tableName: "ZHHPlayer", comment: "")
    case .reachableVia2G: return NSLocalizedString("Reachable via 2G", tableName: "ZHHPlayer", comment: "")
    case .reachableVia3G: return NSLocalizedString("Reachable via 3G", tableName: "ZHHPlayer", comment: "")
    case .reachableVia4G: return NSLocalizedString("Reachable via 4G", tableName: "ZHHPlayer", comment: "")
    case .reachableVia5G: return NSLocalizedString("Reachable via 5G", tableName: "ZHHPlayer", comment: "")
    case .unknown: return NSLocalizedString("Unknown", tableName: "ZHHPlayer", comment: "")
    }
}

// MARK: - 回调包装

/// 状态回调类型
public typealias ZHHReachabilityStatusBlock = (ZHHReachabilityStatus) -> Void

/// SCNetworkReachability 的 C 回调上下文需要引用类型承载闭包
private final class ZHHReachabilityCallbackBox {
    let block: ZHHReachabilityStatusBlock

    init(block: @escaping ZHHReachabilityStatusBlock) { self.block = block }
}

// MARK: - 管理器

/// 网络可达性管理器。
///
/// 职责：监听指定域名 / 地址（默认 IPv6 零地址，即整体网络）的可达性变化，区分 Wi-Fi 与 2G~5G 蜂窝网络。
/// 用法：先调用 `startMonitoring()` 才能获得状态；可用 `setReachabilityStatusChangeBlock` 设置回调，
/// 也可监听 `ZHHReachabilityManager.didChangeNotification` 通知。
/// 注意：可达性只适合用于排查失败原因或触发重试，不应用于阻止用户发起请求。
public final class ZHHReachabilityManager: NSObject {
    // MARK: - 类型属性

    /// 网络状态变化通知名，`userInfo[statusItemKey]` 为 `ZHHReachabilityStatus` 的 rawValue（Int）
    public static let didChangeNotification = Notification.Name("com.ZHHPlayer.reachability.change")

    /// 通知 `userInfo` 中状态值的 key
    public static let statusItemKey = "ZHHNetworkingReachabilityNotificationStatusItem"

    /// 共享的网络可达性管理器
    public static let shared: ZHHReachabilityManager = manager()

    // MARK: - 属性

    /// 当前网络可达性状态（支持 KVO）
    @objc dynamic public private(set) var networkReachabilityStatus: ZHHReachabilityStatus = .unknown

    /// 网络当前是否可达
    @objc dynamic public var isReachable: Bool { isReachableViaWWAN || isReachableViaWiFi }

    /// 当前是否通过蜂窝网络可达
    @objc dynamic public var isReachableViaWWAN: Bool {
        switch networkReachabilityStatus {
        case .reachableVia2G, .reachableVia3G, .reachableVia4G, .reachableVia5G: return true
        default: return false
        }
    }

    /// 当前是否通过 Wi-Fi 可达
    @objc dynamic public var isReachableViaWiFi: Bool { networkReachabilityStatus == .reachableViaWiFi }

    /// 底层可达性对象
    private let networkReachability: SCNetworkReachability?

    /// 状态变化回调
    private var networkReachabilityStatusBlock: ZHHReachabilityStatusBlock?

    // MARK: - 初始化

    /// 使用已有的可达性对象创建管理器
    ///
    /// - Parameter reachability: 需要监听的可达性对象
    public init(reachability: SCNetworkReachability?) {
        networkReachability = reachability
        super.init()
    }

    deinit {
        stopMonitoring()
    }

    // MARK: - 工厂方法

    /// 使用默认地址（IPv6 零地址）创建管理器
    public static func manager() -> ZHHReachabilityManager {
        var address = sockaddr_in6()
        address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        address.sin6_family = sa_family_t(AF_INET6)

        let reachability = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { SCNetworkReachabilityCreateWithAddress(kCFAllocatorDefault, $0) }
        }
        return ZHHReachabilityManager(reachability: reachability)
    }

    /// 为指定域名创建管理器
    ///
    /// - Parameter domain: 用于评估网络可达性的域名
    public static func manager(forDomain domain: String) -> ZHHReachabilityManager {
        ZHHReachabilityManager(reachability: SCNetworkReachabilityCreateWithName(kCFAllocatorDefault, domain))
    }

    /// 为指定 socket 地址创建管理器
    ///
    /// - Parameter address: 用于评估网络可达性的 socket 地址（如 `sockaddr_in6`）
    public static func manager(forAddress address: UnsafePointer<sockaddr>) -> ZHHReachabilityManager {
        ZHHReachabilityManager(reachability: SCNetworkReachabilityCreateWithAddress(kCFAllocatorDefault, address))
    }

    // MARK: - 监听控制

    /// 开始监听网络可达性变化
    public func startMonitoring() {
        stopMonitoring()
        guard let reachability = networkReachability else { return }

        // 状态回调：先更新自身状态，再通知外部
        let box = ZHHReachabilityCallbackBox { [weak self] status in
            guard let self = self else { return }
            self.networkReachabilityStatus = status
            self.networkReachabilityStatusBlock?(status)
        }

        // 上下文通过 retain / release 回调持有 box，保证 C 回调期间 box 有效
        var context = SCNetworkReachabilityContext(
            version: 0,
            info: Unmanaged.passUnretained(box).toOpaque(),
            retain: { info in
                _ = Unmanaged<ZHHReachabilityCallbackBox>.fromOpaque(info).retain()
                return info
            },
            release: { info in Unmanaged<ZHHReachabilityCallbackBox>.fromOpaque(info).release() },
            copyDescription: nil
        )

        let callback: SCNetworkReachabilityCallBack = { _, flags, info in
            guard let info = info else { return }
            let box = Unmanaged<ZHHReachabilityCallbackBox>.fromOpaque(info).takeUnretainedValue()
            ZHHReachabilityManager.postReachabilityStatusChange(flags: flags, block: box.block)
        }

        SCNetworkReachabilitySetCallback(reachability, callback, &context)
        SCNetworkReachabilityScheduleWithRunLoop(reachability, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)

        // 主动获取一次当前状态，避免等到下次变化才有值
        DispatchQueue.global(qos: .background).async {
            var flags = SCNetworkReachabilityFlags()
            if SCNetworkReachabilityGetFlags(reachability, &flags) {
                ZHHReachabilityManager.postReachabilityStatusChange(flags: flags, block: box.block)
            }
        }
    }

    /// 停止监听网络可达性变化
    public func stopMonitoring() {
        guard let reachability = networkReachability else { return }
        SCNetworkReachabilityUnscheduleFromRunLoop(reachability, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        SCNetworkReachabilitySetCallback(reachability, nil, nil)
    }

    // MARK: - 对外方法

    /// 当前网络状态的本地化描述
    public func localizedNetworkReachabilityStatusString() -> String {
        ZHHStringFromNetworkReachabilityStatus(networkReachabilityStatus)
    }

    /// 设置网络状态变化回调
    ///
    /// - Parameter block: 状态变化时在主线程回调
    public func setReachabilityStatusChangeBlock(_ block: ZHHReachabilityStatusBlock?) {
        networkReachabilityStatusBlock = block
    }

    // MARK: - KVO

    /// `isReachable` 等派生属性依赖 `networkReachabilityStatus`
    @objc public override class func keyPathsForValuesAffectingValue(forKey key: String) -> Set<String> {
        if key == "isReachable" || key == "isReachableViaWWAN" || key == "isReachableViaWiFi" {
            return ["networkReachabilityStatus"]
        }
        return super.keyPathsForValuesAffectingValue(forKey: key)
    }
}

// MARK: - 状态计算与派发

private extension ZHHReachabilityManager {
    /// 将系统可达性标志转换为播放器网络状态
    static func reachabilityStatus(for flags: SCNetworkReachabilityFlags) -> ZHHReachabilityStatus {
        let isReachable = flags.contains(.reachable)
        let needsConnection = flags.contains(.connectionRequired)
        let canConnectAutomatically = flags.contains(.connectionOnDemand) || flags.contains(.connectionOnTraffic)
        let canConnectWithoutUserInteraction = canConnectAutomatically && !flags.contains(.interventionRequired)
        let isNetworkReachable = isReachable && (!needsConnection || canConnectWithoutUserInteraction)

        // 不可达
        guard isNetworkReachable else { return .notReachable }

        // 非蜂窝即视为 Wi-Fi
        guard flags.contains(.isWWAN) else { return .reachableViaWiFi }

        // 蜂窝网络：按当前无线接入技术区分代际
        let info = CTTelephonyNetworkInfo()
        guard let technology = info.serviceCurrentRadioAccessTechnology?.values.first else { return .unknown }

        switch technology {
        case CTRadioAccessTechnologyEdge, CTRadioAccessTechnologyGPRS, CTRadioAccessTechnologyCDMA1x:
            return .reachableVia2G
        case CTRadioAccessTechnologyWCDMA, CTRadioAccessTechnologyHSDPA, CTRadioAccessTechnologyHSUPA, CTRadioAccessTechnologyCDMAEVDORev0, CTRadioAccessTechnologyCDMAEVDORevA, CTRadioAccessTechnologyCDMAEVDORevB, CTRadioAccessTechnologyeHRPD:
            return .reachableVia3G
        case CTRadioAccessTechnologyLTE:
            return .reachableVia4G
        case CTRadioAccessTechnologyNRNSA, CTRadioAccessTechnologyNR:
            return .reachableVia5G
        default:
            return .unknown
        }
    }

    /// 在主线程回调状态并发送通知，保证通知顺序与状态变化顺序一致
    static func postReachabilityStatusChange(flags: SCNetworkReachabilityFlags, block: @escaping ZHHReachabilityStatusBlock) {
        let status = reachabilityStatus(for: flags)
        DispatchQueue.main.async {
            block(status)
            let userInfo: [String: Any] = [ZHHReachabilityManager.statusItemKey: status.rawValue]
            NotificationCenter.default.post(name: ZHHReachabilityManager.didChangeNotification, object: nil, userInfo: userInfo)
        }
    }
}
