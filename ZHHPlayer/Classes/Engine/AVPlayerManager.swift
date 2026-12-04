//
//  AVPlayerManager.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  AVFoundation 播放引擎：解码出画，并把系统事件转成 PlayerEngineEvent。
//
import AVFoundation
import Network
import UIKit

/// AVFoundation 播放引擎实现。
///
/// 职责：媒体解码与画面输出，把 AVPlayer / AVPlayerItem 事件投影为 `PlayerEngineEvent`；不关心列表、全屏、小窗、控制栏。
/// 用法：注入 `PlayerSession`；由 `PlayerHost` 挂载 `videoView`；系统画中画可读取 `playerLayer`。
@MainActor
public final class AVPlayerManager: NSObject, PlayerEngine {
    // MARK: - 常量

    /// 缓冲卡死后的重试间隔。
    private static let bufferingRetryDelay: TimeInterval = 3

    // MARK: - 视频视图

    /// 内部 `AVPlayerLayer` 容器；替换 item 时不需要替换视图。
    private let videoLayerView = PlayerVideoView()
    /// 稳定视频区；用 `UIView` 暴露，避免协议与具体子类耦合。
    public var videoView: UIView { videoLayerView }
    /// 底层 `AVPlayerLayer`，供系统画中画等能力使用。
    public var playerLayer: AVPlayerLayer { videoLayerView.playerLayer }
    /// 协议化画中画入口。
    public var pictureInPicturePlayerLayer: AVPlayerLayer? { playerLayer }

    // MARK: - 事件

    /// 引擎事件回调；由 `PlayerSession` 在初始化时注入。
    public var eventHandler: ((PlayerEngineEvent) -> Void)?

    // MARK: - 播放参数

    /// 播放器实例音量，范围 0...1。
    public var volume: Float = 1 {
        didSet {
            volume = min(max(0, volume), 1)
            player?.volume = volume
        }
    }
    /// 是否静音（仅影响播放器实例）。
    public var isMuted = false {
        didSet { player?.isMuted = isMuted }
    }
    /// 播放速率；暂停中设置不会意外拉起播放。
    public var rate: Float = 1 {
        didSet {
            if rate == 0 { rate = 1 }
            // 仅在播放中同步 rate，避免暂停时被意外拉起。
            if let player, abs(player.rate) > 0.00001 { player.rate = rate }
        }
    }
    /// 画面缩放模式。
    public var scalingMode: PlayerScalingMode = .aspectFit {
        didSet { updateScalingMode() }
    }

    // MARK: - 进度只读

    /// 当前播放时间（秒）。
    public var currentTime: TimeInterval {
        guard let item else { return 0 }
        let seconds = item.currentTime().seconds
        return (seconds.isFinite && seconds >= 0) ? seconds : 0
    }
    /// 总时长（秒）；未知时为 0。
    public var duration: TimeInterval {
        guard let item else { return 0 }
        let seconds = item.duration.seconds
        return seconds.isFinite ? max(0, seconds) : 0
    }
    /// 已缓冲到的时间点（秒）。
    public private(set) var bufferTime: TimeInterval = 0

    // MARK: - 内部状态

    /// 当前 `AVPlayer`；未加载时为 nil。
    private var player: AVPlayer?
    /// 当前 `AVPlayerItem`。
    private var item: AVPlayerItem?
    /// 当前资源；停止时用于取消加载。
    private var asset: AVURLAsset?
    /// KVO 观察句柄；`stop` 时统一清空。
    private var observations: [NSKeyValueObservation] = []
    /// 周期进度观察者 token。
    private var timeObserver: Any?
    /// 播完通知观察者。
    private var endObserver: NSObjectProtocol?
    /// 缩略图生成器；与当前 asset 同生共死。
    private var imageGenerator: AVAssetImageGenerator?
    /// 资源未就绪时暂存的 seek 目标。
    private var pendingSeekTime: TimeInterval = 0
    /// item 是否已进入 readyToPlay。
    private var isReady = false
    /// 是否已在缓冲重试调度中，避免重复排队。
    private var isBufferingRetry = false
    /// 业务意图是否应处于播放；用于缓冲恢复与周期 rate 校正。
    private var intendsToPlay = false

    // MARK: - 初始化

    public override init() {
        super.init()
        updateScalingMode()
    }

    // `NSKeyValueObservation` 会在释放时自动失效；播放器和其时间观察者同生共死。
    // 析构器处于非隔离上下文，因此不在这里调用主线程隔离的 `stop()`。
    deinit {}

    // MARK: - PlayerEngine

    /// 加载新媒体；会先停止旧会话，再按配置创建 AVPlayer。
    public func load(_ media: PlayerMedia, configuration: PlayerConfiguration) {
        stopInternal(emitPaused: false)
        intendsToPlay = configuration.autoplay
        pendingSeekTime = media.startTime
        volume = configuration.volume ?? volume
        isMuted = configuration.isMuted
        rate = configuration.rate
        scalingMode = configuration.scalingMode

        // 组装 AVURLAsset 加载选项
        var options: [String: Any] = [:]
        // 该 key 在新版 SDK 不再导出为 Swift 常量，但 AVFoundation 仍以此原始键读取请求头。
        if !media.headers.isEmpty { options["AVURLAssetHTTPHeaderFieldsKey"] = media.headers }
        let asset = AVURLAsset(url: media.url, options: options)
        let item = AVPlayerItem(asset: asset)
        item.canUseNetworkResourcesForLiveStreamingWhilePaused = false
        item.preferredForwardBufferDuration = configuration.preferredForwardBufferDuration

        // 创建 AVPlayer 并套观察者
        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = false
        player.isMuted = isMuted
        player.volume = volume

        // 缩略图生成器与播放入口
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 240, height: 240)

        // 保存 asset/item/player 并接管 timeObserver
        self.asset = asset
        self.item = item
        self.player = player
        self.imageGenerator = generator
        videoLayerView.player = player
        updateScalingMode()
        observe(item: item, player: player, interval: configuration.timeUpdateInterval)
    }

    /// 开始或恢复播放；真实 `.playing` 由 `timeControlStatus` 上报，避免乐观状态回退。
    public func play() {
        guard player != nil else { return }
        intendsToPlay = true
        player?.play()
        player?.rate = rate
    }

    /// 暂停播放；仅取消进行中的 seek，不取消资源加载。真实 `.paused` 由 `timeControlStatus` 上报。
    public func pause() {
        intendsToPlay = false
        player?.pause()
        item?.cancelPendingSeeks()
    }

    /// 停止并释放当前播放资源。
    public func stop() {
        stopInternal(emitPaused: false)
    }

    /// 跳转到指定时间；未就绪时先缓存，就绪后再执行。
    public func seek(to time: TimeInterval, completion: @escaping (Result<Void, PlayerError>) -> Void) {
        guard let player, let item else {
            pendingSeekTime = time
            completion(.success(()))
            return
        }
        guard isReady, item.status == .readyToPlay, duration > 0 else {
            pendingSeekTime = time
            completion(.success(()))
            return
        }
        performSeek(to: time, completion: completion)
    }

    /// 回到开头并继续播放。
    public func replay() {
        seek(to: 0) { [weak self] result in
            guard case .success = result else { return }
            self?.play()
        }
    }

    /// 同步获取当前帧截图；失败时返回 nil。
    public func thumbnailImageAtCurrentTime() -> UIImage? {
        guard let item, let generator = imageGenerator else { return nil }
        let expected = item.currentTime()
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        if let cgImage = try? generator.copyCGImage(at: expected, actualTime: nil) {
            return UIImage(cgImage: cgImage)
        }
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity
        guard let cgImage = try? generator.copyCGImage(at: expected, actualTime: nil) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    /// 异步获取指定时刻截图；不支持或取消时回调 nil。
    public func thumbnailImage(at time: TimeInterval, handler: @escaping (UIImage?) -> Void) {
        guard let generator = imageGenerator, time.isFinite, time >= 0 else {
            handler(nil)
            return
        }
        generator.cancelAllCGImageGeneration()
        let tolerance = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        let cmTime = CMTime(seconds: time, preferredTimescale: 600)
        generator.generateCGImagesAsynchronously(forTimes: [NSValue(time: cmTime)]) { _, cgImage, _, result, _ in
            DispatchQueue.main.async {
                guard result != .cancelled else { return }
                handler(cgImage.map { UIImage(cgImage: $0) })
            }
        }
    }

    // MARK: - 私有：生命周期

    /// 拆除观察者与播放资源；可选补发 paused 事件。
    private func stopInternal(emitPaused: Bool) {
        observations.removeAll()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        item?.cancelPendingSeeks()
        asset?.cancelLoading()
        imageGenerator?.cancelAllCGImageGeneration()
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        item = nil
        asset = nil
        imageGenerator = nil
        videoLayerView.player = nil
        bufferTime = 0
        pendingSeekTime = 0
        isReady = false
        isBufferingRetry = false
        intendsToPlay = false
        if emitPaused { eventHandler?(.paused) }
    }

    /// 对当前 item 执行精确 seek。
    private func performSeek(to time: TimeInterval, completion: @escaping (Result<Void, PlayerError>) -> Void) {
        guard let player, let item else {
            completion(.failure(.seekFailed(description: "No item is loaded.")))
            return
        }
        item.cancelPendingSeeks()
        let timescale = item.duration.timescale == 0 ? 600 : item.duration.timescale
        let target = CMTimeMakeWithSeconds(time, preferredTimescale: timescale)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { finished in
            DispatchQueue.main.async {
                finished
                    ? completion(.success(()))
                    : completion(.failure(.seekFailed(description: "AVPlayer did not complete the seek.")))
            }
        }
    }

    // MARK: - 私有：观察

    /// 注册 item / player 的状态、缓冲、进度与播完观察。
    private func observe(item: AVPlayerItem, player: AVPlayer, interval: TimeInterval) {
        observations = [
            item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                DispatchQueue.main.async { self?.handleStatus(item) }
            },
            item.observe(\.isPlaybackBufferEmpty, options: [.new]) { [weak self] item, _ in
                guard item.isPlaybackBufferEmpty else { return }
                DispatchQueue.main.async { self?.handleBufferEmpty() }
            },
            item.observe(\.isPlaybackLikelyToKeepUp, options: [.new]) { [weak self] item, _ in
                guard item.isPlaybackLikelyToKeepUp else { return }
                DispatchQueue.main.async { self?.handleLikelyToKeepUp() }
            },
            item.observe(\.loadedTimeRanges, options: [.new]) { [weak self] item, _ in
                let time = Self.bufferedTime(for: item, current: player.currentTime())
                DispatchQueue.main.async {
                    self?.bufferTime = time
                    self?.eventHandler?(.buffered(time))
                }
            },
            item.observe(\.presentationSize, options: [.new]) { [weak self] item, _ in
                let size = item.presentationSize
                DispatchQueue.main.async { self?.eventHandler?(.presentationSizeChanged(size)) }
            },
            player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
                DispatchQueue.main.async { self?.handleTimeControlStatus(player) }
            }
        ]
        let cmInterval = CMTime(seconds: interval, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: cmInterval, queue: .main) { [weak self, weak player] _ in
            // AVFoundation 的观察回调不是主 actor 隔离的；先显式回到会话所在的 actor。
            Task { @MainActor [weak self, weak player] in
                guard let self, let player, let item = player.currentItem else { return }
                if self.intendsToPlay && abs(player.rate) < 0.00001 {
                    player.rate = self.rate
                }
                let current = player.currentTime().seconds
                let duration = item.duration.seconds
                guard current.isFinite, duration.isFinite else { return }
                self.eventHandler?(.timeUpdated(current: max(0, current), duration: max(0, duration)))
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.intendsToPlay = false
                self?.eventHandler?(.ended)
            }
        }
    }

    /// 按系统真实播控状态上报 playing / paused；缓冲等待不映射为 paused。
    private func handleTimeControlStatus(_ player: AVPlayer) {
        switch player.timeControlStatus {
        case .playing:
            eventHandler?(.playing)
        case .paused:
            // 仍有播放意图时（起播前 / 缓冲重试）不发 paused，避免状态机回退。
            guard !intendsToPlay else { return }
            eventHandler?(.paused)
        case .waitingToPlayAtSpecifiedRate:
            break
        @unknown default:
            break
        }
    }

    /// 处理 item 状态：就绪后 flush pending seek，失败则上报错误。
    private func handleStatus(_ item: AVPlayerItem) {
        switch item.status {
        case .readyToPlay:
            let wasReady = isReady
            isReady = true
            if !wasReady { eventHandler?(.ready(duration: item.duration.seconds)) }
            player?.isMuted = isMuted
            flushPendingSeekIfNeeded()
        case .failed:
            let error = item.error ?? NSError(
                domain: "ZHHPlayer.AVPlayerManager",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "AVPlayerItem failed without an error."]
            )
            eventHandler?(.failed(.from(error, operation: .assetLoading)))
        case .unknown:
            break
        @unknown default:
            break
        }
    }

    /// 资源就绪后执行暂存的起播 / seek。
    private func flushPendingSeekIfNeeded() {
        guard pendingSeekTime > 0 else { return }
        let target = pendingSeekTime
        pendingSeekTime = 0
        let shouldResume = intendsToPlay
        if shouldResume { player?.pause() }
        performSeek(to: target) { [weak self] result in
            guard let self, case .success = result, shouldResume else { return }
            self.play()
        }
    }

    /// 缓冲空：上报 buffering，并在可达时安排重试。
    private func handleBufferEmpty() {
        eventHandler?(.buffering(true))
        startBufferingRetryIfNeeded()
    }

    /// 缓冲恢复：结束 buffering，并按意图继续播放。
    private func handleLikelyToKeepUp() {
        eventHandler?(.buffering(false))
        if intendsToPlay { player?.play(); player?.rate = rate }
    }

    /// 缓冲卡死时暂停并延迟重试；网络不可达时不排队。
    private func startBufferingRetryIfNeeded() {
        guard !isBufferingRetry, intendsToPlay else { return }
        guard AVPlayerReachability.shared.isReachable else { return }
        isBufferingRetry = true
        player?.pause()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.bufferingRetryDelay) { [weak self] in
            guard let self else { return }
            defer { self.isBufferingRetry = false }
            guard self.intendsToPlay else { return }
            self.play()
            if self.item?.isPlaybackLikelyToKeepUp != true {
                self.startBufferingRetryIfNeeded()
            }
        }
    }

    /// 把缩放模式同步到 `AVPlayerLayer.videoGravity`。
    private func updateScalingMode() {
        switch scalingMode {
        case .aspectFit: videoLayerView.videoGravity = .resizeAspect
        case .aspectFill: videoLayerView.videoGravity = .resizeAspectFill
        case .fill: videoLayerView.videoGravity = .resize
        }
    }

    /// 该计算只读取不可变的 CoreMedia 值，故无需访问主 actor 状态。
    private nonisolated static func bufferedTime(for item: AVPlayerItem, current: CMTime) -> TimeInterval {
        guard let range = item.loadedTimeRanges.first?.timeRangeValue else { return 0 }
        guard CMTimeRangeContainsTime(range, time: current) else {
            return max(0, CMTimeRangeGetEnd(range).seconds)
        }
        return max(0, CMTimeRangeGetEnd(range).seconds)
    }
}

// MARK: - 视频区（AV 实现细节）

/// 以 `AVPlayerLayer` 为根图层的视频区；仅供 `AVPlayerManager` 使用，对外只暴露为 `videoView`。
private final class PlayerVideoView: UIView {
    /// 使用 `AVPlayerLayer` 作为根图层。
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    /// 强转后的播放图层。
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    /// 当前绑定的播放器；赋值会同步到 layer。
    var player: AVPlayer? {
        get { playerLayer.player }
        set { playerLayer.player = newValue }
    }

    /// 画面填充方式。
    var videoGravity: AVLayerVideoGravity {
        get { playerLayer.videoGravity }
        set { playerLayer.videoGravity = newValue }
    }
}

// MARK: - 网络可达性

/// 轻量网络可达性，供缓冲重试判断使用。
private final class AVPlayerReachability {
    /// 单例；全局共享路径监听。
    static let shared = AVPlayerReachability()
    /// 当前是否可达（非 `.unsatisfied`）。
    private(set) var isReachable = true
    /// 系统路径监视器。
    private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in self?.isReachable = path.status != .unsatisfied }
        monitor.start(queue: .main)
    }
}
