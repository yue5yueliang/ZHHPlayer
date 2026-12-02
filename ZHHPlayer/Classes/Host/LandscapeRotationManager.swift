//
//  LandscapeRotationManager.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  横屏全屏旋转管理：transform 动画与系统真横屏方向同步。
//
import UIKit

/// 横屏全屏旋转管理器。
///
/// 职责：管理 `videoView` 进/出横屏全屏的 transform 动画、横屏 Window，以及系统方向同步。
///
/// 宿主契约（必须）：
/// 1. AppDelegate / Scene 的 `application(_:supportedInterfaceOrientationsFor:)` 转发
///    `LandscapeRotationManager.supportedInterfaceOrientations(for:)`；返回非 nil 时直接使用。
/// 2. 同一时刻只允许一个活跃实例：先 `exit()` 再对另一个 `enter()`；Debug 下重复 `enter` 会断言。
/// 3. 发起页建议锁定竖屏：`supportedInterfaceOrientations = .portrait`，由本管理器接管横屏 Window。
///
/// 用法：注入 `PlayerHost` 与展示页 VC，调用 `enter()` / `exit()` / `updateLockedScreen(_:)`。
@MainActor
public final class LandscapeRotationManager: NSObject {
    // MARK: - 依赖与状态

    /// 负责迁移 `videoView` 的 Host。
    public let host: PlayerHost
    /// 是否处于横屏全屏。
    public private(set) var isFullscreen = false
    /// 全屏内是否锁屏（忽略设备旋转）。
    public private(set) var isLockedScreen = false

    // MARK: - 配置与回调

    /// 随 `videoView` 一起迁入 / 迁出全屏的覆盖层（通常是默认控制栏）。
    public weak var overlayView: UIView?
    /// 全屏状态变化。
    public var onFullscreenChanged: ((Bool) -> Void)?
    /// 锁屏状态变化。
    public var onLockChanged: ((Bool) -> Void)?
    /// 是否允许在全屏内跟随设备左右横屏；锁屏时强制忽略。
    public var allowsDeviceRotationInFullscreen = true
    /// 旋转动画时长。
    public var animationDuration: TimeInterval = 0.3

    // MARK: - 内部状态

    /// 当前活跃的旋转管理器，供 AppDelegate 查询方向。
    private static weak var activeManager: LandscapeRotationManager?
    /// 发起全屏的展示页 VC。
    private weak var presentingViewController: UIViewController?
    /// 竖屏小窗所在容器。
    private weak var containerView: UIView?
    /// 进入全屏前的源 window。
    private weak var sourceWindow: UIWindow?
    /// 横屏专用 window。
    private var landscapeWindow: LandscapeWindow?
    /// 横屏根 VC。
    private var landscapeViewController: LandscapeViewController?
    /// 唯一旋转主体：进出全屏只移动 / 变换它。
    private let contentView = UIView()
    /// 动画期铺在 contentView 下方的黑底，避免系统转屏快于 view 时露出页面白底。
    private let backdropView = UIView()
    /// 偏好的左右横屏方向。
    private var preferredLandscapeOrientation: UIInterfaceOrientation = .landscapeRight
    /// 当前已向系统声明的目标方向。
    private var currentOrientation: UIInterfaceOrientation = .portrait
    /// 进出全屏动画进行中。
    private var isAnimating = false
    /// 覆盖层铺满约束。
    private var overlayConstraints: [NSLayoutConstraint] = []
    /// 系统方向略晚于 view transform，让画面先盖住再跟系统转。
    private let geometryRequestDelay: TimeInterval = 0.05

    /// 绑定 Host 与展示页；尚未进入全屏。
    public init(host: PlayerHost, presentingViewController: UIViewController) {
        self.host = host
        self.presentingViewController = presentingViewController
        super.init()
        contentView.backgroundColor = .black
        contentView.clipsToBounds = true
        backdropView.backgroundColor = .black
        backdropView.isUserInteractionEnabled = false
    }

    /// 当前是否存在活跃的全屏旋转会话（含动画中）。
    public static var hasActiveFullscreenSession: Bool {
        guard let manager = activeManager else { return false }
        return manager.isFullscreen || manager.landscapeWindow != nil || manager.isAnimating
    }

    /// 供 AppDelegate `supportedInterfaceOrientationsFor` 查询。
    /// - 横屏 window：返回 `currentOrientation` 对应 mask
    /// - 全屏 session 活跃且查询其它 window：回落 `.portrait`
    /// - 否则返回 nil
    public static func supportedInterfaceOrientations(for window: UIWindow?) -> UIInterfaceOrientationMask? {
        if let landscapeWindow = window as? LandscapeWindow,
           let manager = landscapeWindow.rotationManager {
            return UIInterfaceOrientationMask(rawValue: 1 << UInt(manager.currentOrientation.rawValue))
        }
        if let manager = activeManager, manager.isFullscreen || manager.landscapeWindow != nil {
            return .portrait
        }
        return nil
    }

    /// 宿主一键解析方向：优先本管理器，否则使用 `fallback`。
    ///
    /// AppDelegate 推荐写法：
    /// `return LandscapeRotationManager.resolveSupportedInterfaceOrientations(for: window)`
    public static func resolveSupportedInterfaceOrientations(
        for window: UIWindow?,
        fallback: UIInterfaceOrientationMask = .allButUpsideDown
    ) -> UIInterfaceOrientationMask {
        supportedInterfaceOrientations(for: window) ?? fallback
    }

    /// 进入横屏全屏：transform 与系统横屏并行，结束时无动画交接。
    public func enter(animated: Bool = true, completion: (() -> Void)? = nil) {
        guard !isFullscreen, !isAnimating else {
            completion?()
            return
        }
        guard let container = resolveContainerView(),
              let window = container.window ?? presentingViewController?.view.window else {
            completion?()
            return
        }

        // 单活跃实例契约：已有其它全屏会话时拒绝进入（Release 同样生效），Debug 另断言。
        if let existing = Self.activeManager, existing !== self {
            assertionFailure("LandscapeRotationManager 同时只能有一个活跃实例；请先 exit() 再 enter()。")
            completion?()
            return
        }

        // 记录容器、源 window 并进入动画态
        containerView = container
        sourceWindow = window
        preferredLandscapeOrientation = resolvePreferredLandscapeOrientation()
        let toOrientation = preferredLandscapeOrientation
        isAnimating = true
        Self.activeManager = self

        let sourceFrame = container.convert(container.bounds, to: window)
        prepareContentViewIfNeeded(in: container)

        let controller = makeLandscapeViewController(initialMask: orientationMask(for: toOrientation))
        let landscapeWindow = makeLandscapeWindow(root: controller, scene: window.windowScene)
        landscapeViewController = controller
        self.landscapeWindow = landscapeWindow

        // contentView 挂在原 window 上做 BL 动画；下方铺黑底，避免系统转屏时透出白页。
        let screenBounds = UIScreen.main.bounds
        installBackdrop(in: window, bounds: screenBounds)
        contentView.autoresizingMask = []
        contentView.transform = .identity
        contentView.frame = sourceFrame
        window.addSubview(contentView)
        contentView.layoutIfNeeded()

        // 标记全屏并复位锁屏；动画期内藏控制栏，避免边距跟旋转一起补间
        isFullscreen = true
        isLockedScreen = false
        let overlay = overlayView
        overlay?.alpha = 0

        // 横屏 window 先透明置顶；方向请求略晚于 transform，减少「屏先转、view 后转」露白。
        currentOrientation = toOrientation
        landscapeWindow.isHidden = false
        landscapeWindow.makeKeyAndVisible()
        scheduleInterfaceOrientationRequest(toOrientation, delay: animated ? geometryRequestDelay : 0)

        // 计算旋转期的 bounds、中心与 transform
        let maxSize = max(screenBounds.width, screenBounds.height)
        let minSize = min(screenBounds.width, screenBounds.height)
        let rotationBounds = CGRect(x: 0, y: 0, width: maxSize, height: minSize)
        let rotationCenter = CGPoint(x: minSize * 0.5, y: maxSize * 0.5)
        let targetTransform = rotationTransform(for: toOrientation)

        // 旋转动画闭包
        let animations = { [weak self] in
            guard let self else { return }
            self.contentView.transform = targetTransform
            self.contentView.bounds = rotationBounds
            self.contentView.center = rotationCenter
            self.contentView.layoutIfNeeded()
        }

        // 动画结束：无动画挂入横屏容器
        let finish = { [weak self] in
            guard let self else {
                completion?()
                return
            }
            // 无动画交接：清 transform，挂入横屏容器；黑底可撤。
            UIView.performWithoutAnimation {
                self.contentView.transform = .identity
                controller.view.addSubview(self.contentView)
                self.contentView.frame = landscapeWindow.bounds
                self.contentView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                self.contentView.layoutIfNeeded()
                controller.view.backgroundColor = .black
                self.removeBackdrop()
            }

            // 横屏 VC 解锁并监听设备方向
            controller.setLocked(false)
            controller.startDeviceOrientationMonitoring(enabled: self.allowsDeviceRotationInFullscreen)
            controller.onDeviceOrientationChanged = { [weak self] orientation in
                self?.handleDeviceOrientation(orientation)
            }

            // 收尾：通知全屏回调并恢复控制栏
            self.isAnimating = false
            controller.setNeedsStatusBarAppearanceUpdate()
            // 几何已稳定后再切横屏壳并露出，避免边距跟旋转一起补间
            self.onFullscreenChanged?(true)
            UIView.performWithoutAnimation {
                overlay?.alpha = 1
                overlay?.setNeedsLayout()
                overlay?.layoutIfNeeded()
            }
            completion?()
        }

        // 执行或无动画完成进入
        if animated {
            UIView.animate(withDuration: animationDuration, delay: 0, options: [.curveEaseInOut], animations: animations, completion: { _ in finish() })
        } else {
            animations()
            finish()
        }
    }

    /// 退出全屏：声明竖屏与 transform 旋回并行，结束无动画放回小窗。
    public func exit(animated: Bool = true, completion: (() -> Void)? = nil) {
        guard isFullscreen, !isAnimating else {
            completion?()
            return
        }
        guard let container = containerView ?? resolveContainerView(),
              let sourceWindow = sourceWindow ?? container.window ?? presentingViewController?.view.window,
              landscapeWindow != nil else {
            forceExitWithoutAnimation()
            completion?()
            return
        }

        isAnimating = true
        isLockedScreen = false
        landscapeViewController?.setLocked(false)
        landscapeViewController?.stopDeviceOrientationMonitoring()
        // 旋回期同样藏控制栏，避免横屏壳边距跟 frame 插值一起动
        let overlay = overlayView
        overlay?.alpha = 0

        // 计算旋回起点几何与小窗目标 frame
        let fromOrientation = preferredLandscapeOrientation
        let sourceFrame = container.convert(container.bounds, to: sourceWindow)
        let screenBounds = UIScreen.main.bounds
        let maxSize = max(screenBounds.width, screenBounds.height)
        let minSize = min(screenBounds.width, screenBounds.height)

        installBackdrop(in: sourceWindow, bounds: screenBounds)
        contentView.autoresizingMask = []
        contentView.bounds = CGRect(x: 0, y: 0, width: maxSize, height: minSize)
        contentView.center = CGPoint(x: minSize * 0.5, y: maxSize * 0.5)
        contentView.transform = rotationTransform(for: fromOrientation)
        sourceWindow.addSubview(contentView)
        contentView.layoutIfNeeded()

        // 切回源 window 并隐藏横屏 window
        landscapeViewController?.view.backgroundColor = .clear
        sourceWindow.makeKeyAndVisible()
        landscapeWindow?.isHidden = true

        // 竖屏声明略晚于旋回起步，减少露白。
        currentOrientation = .portrait
        scheduleInterfaceOrientationRequest(.portrait, delay: animated ? geometryRequestDelay : 0)

        // 旋回竖屏的动画闭包
        let animations = { [weak self] in
            guard let self else { return }
            self.contentView.transform = .identity
            self.contentView.frame = sourceFrame
            self.contentView.layoutIfNeeded()
        }

        // 结束：放回小窗并拆除横屏 window
        let finish = { [weak self] in
            guard let self else {
                completion?()
                return
            }
            UIView.performWithoutAnimation {
                container.addSubview(self.contentView)
                self.contentView.frame = container.bounds
                self.contentView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                self.removeBackdrop()
            }
            self.teardownLandscapeWindow()
            self.isFullscreen = false
            self.isLockedScreen = false
            self.onFullscreenChanged?(false)
            self.onLockChanged?(false)
            UIView.performWithoutAnimation {
                overlay?.alpha = 1
                overlay?.setNeedsLayout()
                overlay?.layoutIfNeeded()
            }
            Self.activeManager = nil
            self.requestInterfaceOrientation(.portrait)
            self.isAnimating = false
            completion?()
        }

        // 执行或无动画完成退出
        if animated {
            UIView.animate(withDuration: animationDuration, delay: 0, options: [.curveEaseInOut], animations: animations, completion: { _ in finish() })
        } else {
            animations()
            finish()
        }
    }

    /// 切换锁屏；锁定后忽略设备旋转，仅保留当前横屏方向。
    public func updateLockedScreen(_ locked: Bool) {
        guard isFullscreen else { return }
        isLockedScreen = locked
        landscapeViewController?.setLocked(locked)
        if locked {
            landscapeViewController?.stopDeviceOrientationMonitoring()
            currentOrientation = preferredLandscapeOrientation
            requestInterfaceOrientation(preferredLandscapeOrientation)
        } else if allowsDeviceRotationInFullscreen {
            landscapeViewController?.startDeviceOrientationMonitoring(enabled: true)
            currentOrientation = preferredLandscapeOrientation
            requestInterfaceOrientation(preferredLandscapeOrientation)
        }
        onLockChanged?(locked)
    }

    // MARK: - 私有：进出全屏

    /// 异常路径下无动画强制退出并复位方向。
    private func forceExitWithoutAnimation() {
        landscapeViewController?.stopDeviceOrientationMonitoring()
        removeBackdrop()
        if let container = containerView ?? resolveContainerView() {
            ensureHostAndOverlayInContentView()
            container.addSubview(contentView)
            contentView.transform = .identity
            contentView.frame = container.bounds
            contentView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        } else {
            host.detach()
            overlayView?.removeFromSuperview()
            contentView.removeFromSuperview()
        }
        currentOrientation = .portrait
        teardownLandscapeWindow()
        isFullscreen = false
        isLockedScreen = false
        onFullscreenChanged?(false)
        onLockChanged?(false)
        overlayView?.alpha = 1
        Self.activeManager = nil
        requestInterfaceOrientation(.portrait)
        isAnimating = false
    }

    /// 在 window 上铺满黑底；调用方随后再 add contentView，保证黑底在下。
    private func installBackdrop(in window: UIWindow, bounds: CGRect) {
        backdropView.frame = bounds
        backdropView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdropView.removeFromSuperview()
        window.addSubview(backdropView)
    }

    /// 移除动画期黑底。
    private func removeBackdrop() {
        backdropView.removeFromSuperview()
    }

    /// 延迟请求系统方向，让 view transform 先起步盖住画面。
    private func scheduleInterfaceOrientationRequest(_ orientation: UIInterfaceOrientation, delay: TimeInterval) {
        if delay <= 0 {
            requestInterfaceOrientation(orientation)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.isAnimating || self.isFullscreen else { return }
            self.requestInterfaceOrientation(orientation)
        }
    }

    /// 全屏内跟随设备左右横屏；锁屏或动画中忽略。
    private func handleDeviceOrientation(_ deviceOrientation: UIDeviceOrientation) {
        guard isFullscreen, !isLockedScreen, allowsDeviceRotationInFullscreen, !isAnimating else { return }
        let orientation: UIInterfaceOrientation
        switch deviceOrientation {
        case .landscapeLeft: orientation = .landscapeRight
        case .landscapeRight: orientation = .landscapeLeft
        default: return
        }
        guard orientation != preferredLandscapeOrientation else { return }
        preferredLandscapeOrientation = orientation
        currentOrientation = orientation
        requestInterfaceOrientation(orientation)
    }

    /// 解析竖屏小窗容器：优先缓存，其次 Host 容器。
    private func resolveContainerView() -> UIView? {
        if let containerView { return containerView }
        let hostContainer = host.containerView
        if hostContainer === contentView { return contentView.superview }
        return hostContainer
    }

    /// 确保 contentView 已挂入容器，并装好 Host / 覆盖层。
    private func prepareContentViewIfNeeded(in container: UIView) {
        ensureHostAndOverlayInContentView()
        if contentView.superview !== container {
            contentView.transform = .identity
            contentView.frame = container.bounds
            contentView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            container.addSubview(contentView)
        }
    }

    /// 把 Host 与覆盖层都迁入 contentView。
    private func ensureHostAndOverlayInContentView() {
        if host.containerView !== contentView {
            host.attach(to: contentView)
        }
        attachOverlay(to: contentView)
    }

    /// 将覆盖层铺满指定容器。
    private func attachOverlay(to container: UIView) {
        guard let overlayView else { return }
        if overlayView.superview === container, !overlayConstraints.isEmpty { return }

        // 覆盖层换容器：先拆旧约束再铺满
        NSLayoutConstraint.deactivate(overlayConstraints)
        overlayConstraints.removeAll()
        overlayView.removeFromSuperview()
        overlayView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(overlayView)
        overlayConstraints = [
            overlayView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            overlayView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            overlayView.topAnchor.constraint(equalTo: container.topAnchor),
            overlayView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ]
        NSLayoutConstraint.activate(overlayConstraints)
    }

    /// 计算 BL 旋转用的 transform。
    private func rotationTransform(for orientation: UIInterfaceOrientation) -> CGAffineTransform {
        switch orientation {
        case .landscapeLeft: return CGAffineTransform(rotationAngle: -.pi / 2)
        case .landscapeRight: return CGAffineTransform(rotationAngle: .pi / 2)
        default: return .identity
        }
    }

    /// 单方向对应的 orientation mask。
    private func orientationMask(for orientation: UIInterfaceOrientation) -> UIInterfaceOrientationMask {
        UIInterfaceOrientationMask(rawValue: 1 << UInt(orientation.rawValue))
    }

    /// 创建横屏根 VC。
    private func makeLandscapeViewController(initialMask: UIInterfaceOrientationMask) -> LandscapeViewController {
        let controller = LandscapeViewController()
        controller.lockedOrientationMask = initialMask
        controller.statusBarHidden = false
        controller.view.backgroundColor = .clear
        controller.onCloseRequested = { [weak self] in self?.exit(animated: true) }
        return controller
    }

    /// 创建横屏专用 window。
    private func makeLandscapeWindow(root: UIViewController, scene: UIWindowScene?) -> LandscapeWindow {
        let window: LandscapeWindow
        if let scene {
            window = LandscapeWindow(windowScene: scene)
        } else {
            window = LandscapeWindow(frame: UIScreen.main.bounds)
        }
        window.frame = UIScreen.main.bounds
        window.rootViewController = root
        window.rotationManager = self
        window.isHidden = true
        return window
    }

    /// 拆除横屏 window 并恢复源 window 为 key。
    private func teardownLandscapeWindow() {
        landscapeWindow?.isHidden = true
        landscapeWindow?.rootViewController = nil
        landscapeWindow?.rotationManager = nil
        landscapeWindow = nil
        landscapeViewController = nil
        if let sourceWindow {
            sourceWindow.makeKeyAndVisible()
        }
    }

    /// 按当前设备方向选择偏好横屏。
    private func resolvePreferredLandscapeOrientation() -> UIInterfaceOrientation {
        switch UIDevice.current.orientation {
        case .landscapeLeft: return .landscapeRight
        case .landscapeRight: return .landscapeLeft
        default: return .landscapeRight
        }
    }

    /// YueYe 式强制方向：与 transform 动画并行调用，而不是动画后再调。
    private func requestInterfaceOrientation(_ orientation: UIInterfaceOrientation) {
        let mask = orientationMask(for: orientation)
        if orientation.isLandscape {
            landscapeViewController?.lockedOrientationMask = isLockedScreen ? mask : .landscape
        } else {
            landscapeViewController?.lockedOrientationMask = .portrait
        }
        landscapeViewController?.refreshSupportedOrientationsIfNeeded()

        if #available(iOS 16.0, *) {
            presentingViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            sourceWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            landscapeWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()

            // 解析 WindowScene 并请求 geometry 更新
            let scene = landscapeWindow?.windowScene
                ?? sourceWindow?.windowScene
                ?? presentingViewController?.view.window?.windowScene
            guard let scene else { return }
            let preferences = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: mask)
            scene.requestGeometryUpdate(preferences) { _ in }
        } else {
            UIDevice.current.setValue(UIInterfaceOrientation.unknown.rawValue, forKey: "orientation")
            UIDevice.current.setValue(orientation.rawValue, forKey: "orientation")
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }
}

// MARK: - 横屏专用 Window

/// 横屏全屏专用窗口：背景强制透明，避免盖住原 window 上的旋转动画。
final class LandscapeWindow: UIWindow {
    /// 反向引用管理器，供方向查询。
    weak var rotationManager: LandscapeRotationManager?

    /// 强制透明；忽略外部写入。
    override var backgroundColor: UIColor? {
        get { super.backgroundColor }
        set {}
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    override init(windowScene: UIWindowScene) {
        super.init(windowScene: windowScene)
        commonInit()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 统一设置 windowLevel 与透明背景。
    private func commonInit() {
        windowLevel = UIWindow.Level(rawValue: UIWindow.Level.statusBar.rawValue - 1)
        super.backgroundColor = .clear
        isHidden = true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let rootSuperview = subviews.first {
            UIView.performWithoutAnimation {
                for view in rootSuperview.subviews where view !== rootViewController?.view && type(of: view) == UIView.self {
                    view.backgroundColor = .clear
                    for subview in view.subviews { subview.backgroundColor = .clear }
                }
            }
        }
        rootViewController?.view.frame = bounds
    }
}

// MARK: - 全屏页

/// 横屏全屏根控制器：声明支持方向，并可选监听设备左右横屏。
@MainActor
final class LandscapeViewController: UIViewController {
    /// 关闭全屏请求（如手势退出）。
    var onCloseRequested: (() -> Void)?
    /// 设备方向变化回调。
    var onDeviceOrientationChanged: ((UIDeviceOrientation) -> Void)?
    /// 当前锁定 / 声明的方向 mask。
    var lockedOrientationMask: UIInterfaceOrientationMask = .landscape
    /// 是否隐藏状态栏。
    var statusBarHidden = false {
        didSet { setNeedsStatusBarAppearanceUpdate() }
    }

    /// 是否正在监听设备方向。
    private var isMonitoringDeviceOrientation = false
    /// 锁屏后禁止自动旋转。
    private var isLocked = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override var prefersStatusBarHidden: Bool { statusBarHidden }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .slide }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var shouldAutorotate: Bool { !isLocked }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { lockedOrientationMask }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        if lockedOrientationMask == .landscapeLeft { return .landscapeLeft }
        if lockedOrientationMask == .landscapeRight { return .landscapeRight }
        if lockedOrientationMask == .portrait { return .portrait }
        return .landscapeRight
    }

    /// 更新锁屏；锁定后禁止自动旋转。
    func setLocked(_ locked: Bool) {
        isLocked = locked
        refreshSupportedOrientationsIfNeeded()
    }

    /// iOS16+ 通知系统刷新支持方向。
    func refreshSupportedOrientationsIfNeeded() {
        if #available(iOS 16.0, *) {
            setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }

    /// 开始监听设备方向，用于全屏内左右横屏切换。
    func startDeviceOrientationMonitoring(enabled: Bool) {
        guard enabled else { return }
        guard !isMonitoringDeviceOrientation else { return }
        isMonitoringDeviceOrientation = true
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(deviceOrientationDidChange),
            name: UIDevice.orientationDidChangeNotification,
            object: nil
        )
    }

    /// 停止设备方向监听。
    func stopDeviceOrientationMonitoring() {
        guard isMonitoringDeviceOrientation else { return }
        isMonitoringDeviceOrientation = false
        NotificationCenter.default.removeObserver(self, name: UIDevice.orientationDidChangeNotification, object: nil)
        UIDevice.current.endGeneratingDeviceOrientationNotifications()
    }

    @objc private func deviceOrientationDidChange() {
        onDeviceOrientationChanged?(UIDevice.current.orientation)
    }
}
