//
//  ZHHNetworkSpeedMonitor.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  网速监测：定时采样上下行流量，通过通知向外抛出可读网速文案。
//
import Foundation
import Darwin

// MARK: - 通知名与 userInfo key

/// 下载网速变化通知，userInfo 中通过 `ZHHNetworkSpeedNotificationKey` 取网速字符串
public let ZHHDownloadNetworkSpeedNotificationKey = Notification.Name("ZHHDownloadNetworkSpeedNotificationKey")

/// 上传网速变化通知，userInfo 中通过 `ZHHNetworkSpeedNotificationKey` 取网速字符串
public let ZHHUploadNetworkSpeedNotificationKey = Notification.Name("ZHHUploadNetworkSpeedNotificationKey")

/// 网速通知 userInfo 中网速字符串（如 `128KB/s`）对应的 key
public let ZHHNetworkSpeedNotificationKey = "ZHHNetworkSpeedNotificationKey"

// MARK: - ZHHNetworkSpeedMonitor

/// 网速监听器。
///
/// 职责：每秒读取一次网卡累计收发字节数（排除回环网卡 `lo`），
/// 与上一次的差值即为这 1 秒内的下载 / 上传速度，并通过通知广播。
/// 用法：`startNetworkSpeedMonitor()` 开始、`stopNetworkSpeedMonitor()` 停止，监听 `ZHHDownloadNetworkSpeedNotificationKey`。
public final class ZHHNetworkSpeedMonitor {
    // MARK: - 属性

    /// 最近一次下载速度，如 `128KB/s`
    public private(set) var downloadNetworkSpeed: String = ""

    /// 最近一次上传速度，如 `12KB/s`
    public private(set) var uploadNetworkSpeed: String = ""

    /// 上一次采样的累计接收字节数（0 表示尚未采样）
    private var lastInputBytes: UInt32 = 0

    /// 上一次采样的累计发送字节数（0 表示尚未采样）
    private var lastOutputBytes: UInt32 = 0

    /// 每秒采样的定时器
    private var timer: Timer?

    // MARK: - 初始化

    /// 创建网速监听器
    public init() {}

    deinit {
        stopNetworkSpeedMonitor()
    }

    // MARK: - 对外方法

    /// 开始监听网速：立即采样一次，随后每秒采样（common 模式，滑动时也不中断）
    public func startNetworkSpeedMonitor() {
        guard timer == nil else { return }

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.checkNetworkSpeed() }
        self.timer = timer
        RunLoop.current.add(timer, forMode: .common)
        timer.fire()
    }

    /// 停止监听网速
    public func stopNetworkSpeedMonitor() {
        guard let timer = timer, timer.isValid else { return }
        timer.invalidate()
        self.timer = nil
    }
}

// MARK: - 采样

private extension ZHHNetworkSpeedMonitor {
    /// 把字节数格式化为 B / KB / MB / GB 字符串
    func string(withBytes bytes: Int32) -> String {
        let kb = 1024
        let mb = 1024 * 1024
        let gb = 1024 * 1024 * 1024
        let value = Int(bytes)

        if value < kb { return "\(value)B" }
        if value < mb { return String(format: "%.0fKB", Double(value) / Double(kb)) }
        if value < gb { return String(format: "%.1fMB", Double(value) / Double(mb)) }
        return String(format: "%.1fGB", Double(value) / Double(gb))
    }

    /// 读取全部网卡累计收发字节数，与上次采样做差得到网速并发出通知
    func checkNetworkSpeed() {
        var ifaList: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaList) != -1 else { return }

        var inputBytes: UInt32 = 0
        var outputBytes: UInt32 = 0

        // 遍历链路层网卡，累加非回环网卡的收发字节数
        var cursor = ifaList
        while let ifa = cursor {
            cursor = ifa.pointee.ifa_next

            guard let address = ifa.pointee.ifa_addr, Int32(address.pointee.sa_family) == AF_LINK else { continue }

            let flags = ifa.pointee.ifa_flags
            let isUp = flags & UInt32(IFF_UP) != 0
            let isRunning = flags & UInt32(IFF_RUNNING) != 0
            if !isUp && !isRunning { continue }

            guard let data = ifa.pointee.ifa_data else { continue }

            if strncmp(ifa.pointee.ifa_name, "lo", 2) != 0 {
                let interfaceData = data.assumingMemoryBound(to: if_data.self).pointee
                inputBytes = inputBytes &+ interfaceData.ifi_ibytes
                outputBytes = outputBytes &+ interfaceData.ifi_obytes
            }
        }
        freeifaddrs(ifaList)

        // 下载速度：与上次累计值的差
        if lastInputBytes != 0 {
            let delta = Int32(bitPattern: inputBytes &- lastInputBytes)
            downloadNetworkSpeed = string(withBytes: delta) + "/s"
            let userInfo = [ZHHNetworkSpeedNotificationKey: downloadNetworkSpeed]
            NotificationCenter.default.post(name: ZHHDownloadNetworkSpeedNotificationKey, object: nil, userInfo: userInfo)
        }
        lastInputBytes = inputBytes

        // 上传速度：与上次累计值的差
        if lastOutputBytes != 0 {
            let delta = Int32(bitPattern: outputBytes &- lastOutputBytes)
            uploadNetworkSpeed = string(withBytes: delta) + "/s"
            let userInfo = [ZHHNetworkSpeedNotificationKey: uploadNetworkSpeed]
            NotificationCenter.default.post(name: ZHHUploadNetworkSpeedNotificationKey, object: nil, userInfo: userInfo)
        }
        lastOutputBytes = outputBytes
    }
}
