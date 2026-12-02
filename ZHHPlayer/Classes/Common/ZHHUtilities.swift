//
//  ZHHUtilities.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  库内通用工具：资源 Bundle 定位、时间格式化、纯色图与安全区辅助。
//
import UIKit

// MARK: - 资源 Bundle 定位

/// 仅用于通过 `Bundle(for:)` 定位 ZHHPlayer 所在 Bundle 的占位类
private final class ZHHPlayerBundleToken {}

/// 库内资源 Bundle 定位（图标、PrivacyInfo 等）。
///
/// 职责：在 CocoaPods / 静态库等多种集成方式下解析 `ZHHPlayer.bundle`（由 `resource_bundles` 生成）。
/// 用法：`ZHHPlayerBundle.bundle` 传给 `UIImage(named:in:compatibleWith:)`。
enum ZHHPlayerBundle {

    /// 资源 Bundle；找不到具名 bundle 时回退到模块主 Bundle
    static var bundle: Bundle {
        let candidates: [Bundle] = [Bundle(for: ZHHPlayerBundleToken.self), .main]
        for candidate in candidates {
            if let url = candidate.url(forResource: "ZHHPlayer", withExtension: "bundle"), let resource = Bundle(url: url) {
                return resource
            }
        }
        return Bundle(for: ZHHPlayerBundleToken.self)
    }
}

// MARK: - ZHHUtilities

/// 控制层通用工具集。
///
/// 职责：时间格式化、纯色图生成、从 Assets 加载图片、机型 / 屏幕 / 窗口辅助。
/// 用法：`ZHHUtilities.imageNamed("ic_player_play")`、`ZHHUtilities.convertTimeSecond(125)`。
public enum ZHHUtilities {
    // MARK: - 屏幕

    /// 屏幕宽度
    public static var screenWidth: CGFloat { UIScreen.main.bounds.size.width }

    /// 屏幕高度
    public static var screenHeight: CGFloat { UIScreen.main.bounds.size.height }

    // MARK: - 颜色

    /// 通过 0xRRGGBB 十六进制数值生成颜色（alpha 固定为 1）
    ///
    /// - Parameter hex: 十六进制颜色值，例如 `0xF9CF0E`
    public static func color(hex: UInt32) -> UIColor {
        let red = CGFloat((hex & 0xFF0000) >> 16) / 255.0
        let green = CGFloat((hex & 0xFF00) >> 8) / 255.0
        let blue = CGFloat(hex & 0xFF) / 255.0
        return UIColor(red: red, green: green, blue: blue, alpha: 1.0)
    }

    // MARK: - 时间格式化

    /// 把秒数格式化为 `mm:ss` 或 `HH:mm:ss`
    ///
    /// - Parameter timeSecond: 秒数
    /// - Returns: 不足 1 分钟为 `00:ss`，不足 1 小时为 `mm:ss`，否则为 `HH:mm:ss`
    public static func convertTimeSecond(_ timeSecond: Int) -> String {
        if timeSecond < 60 { return String(format: "00:%02d", timeSecond) }
        if timeSecond < 3600 { return String(format: "%02d:%02d", timeSecond / 60, timeSecond % 60) }
        return String(format: "%02d:%02d:%02d", timeSecond / 3600, timeSecond % 3600 / 60, timeSecond % 60)
    }

    // MARK: - 图片

    /// 生成指定颜色与尺寸的纯色图
    ///
    /// - Parameters:
    ///   - color: 填充颜色
    ///   - size: 图片尺寸，宽或高 <= 0 时返回 nil
    public static func image(with color: UIColor, size: CGSize) -> UIImage? {
        guard size.width > 0, size.height > 0 else { return nil }

        let rect = CGRect(origin: .zero, size: size)
        UIGraphicsBeginImageContextWithOptions(rect.size, false, 0)
        defer { UIGraphicsEndImageContext() }

        guard let context = UIGraphicsGetCurrentContext() else { return nil }
        context.setFillColor(color.cgColor)
        context.fill(rect)
        return UIGraphicsGetImageFromCurrentImageContext()
    }

    /// 从 `ZHHPlayer` 资源 Bundle 的 Asset Catalog 加载图片。
    ///
    /// - Parameter name: imageset 名，例如 `ic_player_play`
    public static func imageNamed(_ name: String) -> UIImage? {
        guard !name.isEmpty else { return nil }
        return UIImage(named: name, in: ZHHPlayerBundle.bundle, compatibleWith: nil)
    }

    // MARK: - 控制栏阴影尺寸

    /// 按播放器高度计算阴影栏高度：比例为主，再用 min/max 夹紧（列表小窗不过矮、全屏不过高）
    ///
    /// - Parameters:
    ///   - playerHeight: 当前播放器（控制层）高度
    ///   - ratio: 占播放器高度的比例
    ///   - minHeight: 下限，保证控件可点可读
    ///   - maxHeight: 上限，避免全屏时阴影过厚
    static func playerShadowHeight(playerHeight: CGFloat, ratio: CGFloat, minHeight: CGFloat, maxHeight: CGFloat) -> CGFloat {
        guard playerHeight > 0 else { return minHeight }
        return min(max(playerHeight * ratio, minHeight), maxHeight)
    }

    // MARK: - 窗口与方向

    /// 当前前台激活的 keyWindow（替代已废弃的 `UIApplication.keyWindow`）
    static var keyWindow: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return activeScene?.windows.first { $0.isKeyWindow } ?? activeScene?.windows.first
    }

    /// 界面当前是否为横屏（替代已废弃的 `UIApplication.statusBarOrientation`）
    ///
    /// - Parameter view: 优先使用该视图所在 windowScene 的方向，视图不在窗口中时使用 keyWindow 所在场景
    static func isInterfaceLandscape(for view: UIView? = nil) -> Bool {
        let scene = view?.window?.windowScene ?? keyWindow?.windowScene
        return scene?.interfaceOrientation.isLandscape ?? false
    }

    /// 读取视图有效安全区；自身为 0 时回退到 window / keyWindow（layout 早期或未贴边时常见）
    ///
    /// - Parameter view: 优先取该视图及其 window 的安全区
    static func safeAreaInsets(for view: UIView?) -> UIEdgeInsets {
        if let view {
            let insets = view.safeAreaInsets
            if insets != .zero { return insets }
            if let windowInsets = view.window?.safeAreaInsets, windowInsets != .zero {
                return windowInsets
            }
        }
        return keyWindow?.safeAreaInsets ?? .zero
    }
}
