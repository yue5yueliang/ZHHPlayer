//
//  PlayerPreloadPool.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 12/4/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  跟焦预加载池：当前之后最多 N 条、每条约 M 秒缓冲，promote 移交 Session 以保留首帧。
//

import Foundation

/// 跟焦预加载池。
///
/// 职责：按窗口维护多路静音预载 Session，缓冲达标后可供 `promote`；不负责翻页 UI。
/// 用法：停稳后传入「当前之后」的条目；滑到某条时 `promote(id:)` 取出 Session 再 `Host.attach` + `play`。
@MainActor
public final class PlayerPreloadPool {

    // MARK: - 槽位

    /// 内部槽：一条预载媒体对应一路 Session 与观察。
    private final class Slot {
        /// 业务主键（vid）。
        let id: String
        /// 当前媒体；URL 变更时可原地刷新。
        var item: PlayerPreloadItem
        /// 静音预载会话。
        let session: PlayerSession
        /// 对外槽位态。
        var state: PlayerPreloadSlotState = .idle
        /// 已缓冲到的时间点（秒）。
        var bufferedTime: TimeInterval = 0
        /// Session 事件取消句柄。
        var cancelObserve: (() -> Void)?
        /// 本次 load 是否已达到目标缓冲，避免重复 pause / 回调。
        var didSatisfyTarget = false

        /// 创建槽位。
        init(id: String, item: PlayerPreloadItem, session: PlayerSession) {
            self.id = id
            self.item = item
            self.session = session
        }
    }

    // MARK: - 配置与依赖

    /// 池配置。
    public private(set) var configuration: PlayerPreloadConfiguration
    /// 网络档位提供方；默认 `PlayerPreloadNetworkPathProvider`。
    public private(set) var networkProvider: PlayerPreloadNetworkProviding
    /// 创建预载引擎；默认 `AVPlayerManager`。
    public var engineFactory: () -> PlayerEngine = { AVPlayerManager() }

    /// 当前窗口内条目（只读快照）。
    public private(set) var windowItems: [PlayerPreloadItem] = []
    /// 当前网络档位（只读）。
    public private(set) var currentTier: PlayerNetworkTier = .unknown
    /// 正式播放是否处于重缓冲：为 true 时降低预载并发，把带宽让给当前页。
    public var isPlayingBuffering = false {
        didSet {
            // 带宽策略变化后立刻重调度
            pumpLoads()
        }
    }

    /// 槽位态变化（id, state），主线程。
    public var onSlotStateChanged: ((String, PlayerPreloadSlotState) -> Void)?

    // MARK: - 私有状态

    /// id → 槽位。
    private var slots: [String: Slot] = [:]
    /// 待 load / 重试的 id 队列（FIFO；force 时可插队）。
    private var loadOrder: [String] = []

    // MARK: - 初始化

    /// 创建预加载池。
    ///
    /// - Parameters:
    ///   - configuration: 窗口 / 秒数 / Session 模板。
    ///   - networkProvider: 网络档位；传 nil 则用默认 `PlayerPreloadNetworkPathProvider`。
    public init(
        configuration: PlayerPreloadConfiguration = .default,
        networkProvider: PlayerPreloadNetworkProviding? = nil
    ) {
        self.configuration = configuration
        let provider = networkProvider ?? PlayerPreloadNetworkPathProvider()
        self.networkProvider = provider
        currentTier = provider.currentTier

        // 档位变化时按新限额收敛窗口（回调可能非隔离域，回主隔离）
        provider.onTierChanged = { [weak self] tier in
            Task { @MainActor in
                self?.handleTierChanged(tier)
            }
        }
    }

    deinit {}

    // MARK: - 配置

    /// 替换池配置并按新限额收敛当前窗口。
    public func updateConfiguration(_ configuration: PlayerPreloadConfiguration) {
        self.configuration = configuration
        applyWindow(windowItems)
    }

    /// 替换网络档位提供方，并立即按新档位收敛窗口。
    public func updateNetworkProvider(_ provider: PlayerPreloadNetworkProviding) {
        // 拆掉旧回调，避免双通道
        networkProvider.onTierChanged = nil
        networkProvider = provider
        currentTier = provider.currentTier
        provider.onTierChanged = { [weak self] tier in
            Task { @MainActor in
                self?.handleTierChanged(tier)
            }
        }
        applyWindow(windowItems)
    }

    // MARK: - 窗口

    /// 更新预加载窗口：传入「当前播放之后」的候选（库会再按档位截断为最多 N 条）。
    ///
    /// - Parameter items: 已按播放顺序排好的后续条目；不要包含当前正在播的那条。
    public func updateWindow(items: [PlayerPreloadItem]) {
        applyWindow(items)
    }

    /// 取消全部预载并清空窗口。
    public func cancelAll() {
        windowItems = []
        loadOrder.removeAll()
        // 拷贝 keys，避免遍历中修改字典
        let ids = Array(slots.keys)
        for id in ids {
            recycleSlot(id: id)
        }
    }

    /// 取消指定 id，并继续调度队列里剩余任务。
    public func cancel(id: String) {
        windowItems.removeAll { $0.id == id }
        loadOrder.removeAll { $0 == id }
        recycleSlot(id: id)
        pumpLoads()
    }

    // MARK: - 查询

    /// 槽位状态；无槽为 `idle`。
    public func state(for id: String) -> PlayerPreloadSlotState {
        slots[id]?.state ?? .idle
    }

    /// 已缓冲到的时间（秒）。
    public func bufferedTime(for id: String) -> TimeInterval {
        slots[id]?.bufferedTime ?? 0
    }

    /// 仍在池内的 Session（promote 后不再返回）。
    public func session(for id: String) -> PlayerSession? {
        slots[id]?.session
    }

    // MARK: - Promote

    /// 将预载 Session 移出池并切换为正式播放配置；未命中返回 nil。
    ///
    /// 调用方应：`host.replaceSession(promoted)` → `attach` → `play()`，避免对同 URL 再 `load`。
    public func promote(id: String) -> PlayerSession? {
        guard let slot = slots.removeValue(forKey: id) else { return nil }

        // 从窗口与队列摘掉
        windowItems.removeAll { $0.id == id }
        loadOrder.removeAll { $0 == id }
        slot.cancelObserve?()
        slot.cancelObserve = nil

        // 套正式播放配置并取消静音
        var playing = configuration.playingConfiguration
        playing.preferredForwardBufferDuration = configuration.preferredForwardBufferDuration
        slot.session.updateConfiguration(playing)
        slot.session.isMuted = false

        pumpLoads()
        return slot.session
    }

    // MARK: - 私有：窗口收敛

    /// 网络档位变化：更新当前档并按新限额重算窗口。
    private func handleTierChanged(_ tier: PlayerNetworkTier) {
        currentTier = tier
        applyWindow(windowItems)
    }

    /// 按当前档位截断窗口：回收窗外、补齐窗内、再调度 load。
    private func applyWindow(_ items: [PlayerPreloadItem]) {
        let limits = configuration.limits(for: currentTier)
        let trimmed = Array(items.prefix(limits.maxPreloadCount))
        windowItems = trimmed

        let wanted = Set(trimmed.map(\.id))

        // 回收窗外槽，释放 AVPlayer
        for id in slots.keys where !wanted.contains(id) {
            recycleSlot(id: id)
        }
        loadOrder.removeAll { !wanted.contains($0) }

        // 窗内：已有槽检查 URL 是否变更；没有则建槽入队
        for item in trimmed {
            if let existing = slots[item.id] {
                if existing.item.media.url != item.media.url {
                    existing.item = item
                    existing.didSatisfyTarget = false
                    existing.bufferedTime = 0
                    enqueueLoad(id: item.id, force: true)
                }
            } else {
                createSlot(for: item)
                enqueueLoad(id: item.id, force: false)
            }
        }

        pumpLoads()
    }

    /// 新建静音预载槽并订阅事件。
    private func createSlot(for item: PlayerPreloadItem) {
        var preloadConfig = configuration.preloadConfiguration
        preloadConfig.preferredForwardBufferDuration = configuration.preferredForwardBufferDuration
        let session = PlayerSession(engine: engineFactory(), configuration: preloadConfig)
        let slot = Slot(id: item.id, item: item, session: session)
        slots[item.id] = slot
        bindSlot(slot)
        updateSlotState(slot, .idle)
    }

    /// 订阅槽位 Session 事件（先取消旧订阅）。
    private func bindSlot(_ slot: Slot) {
        slot.cancelObserve?()
        slot.cancelObserve = slot.session.observe { [weak self, weak slot] event in
            guard let self, let slot else { return }
            self.handleSlotEvent(slot, event)
        }
    }

    /// 停播并移除槽位。
    private func recycleSlot(id: String) {
        guard let slot = slots.removeValue(forKey: id) else { return }
        slot.cancelObserve?()
        slot.cancelObserve = nil
        slot.session.stop()
        updateSlotState(slot, .idle)
    }

    // MARK: - 私有：加载调度

    /// 入队待 load；`force` 时插到队首（用于同 id 换 URL）。
    private func enqueueLoad(id: String, force: Bool) {
        if force {
            loadOrder.removeAll { $0 == id }
            loadOrder.insert(id, at: 0)
            return
        }
        guard !loadOrder.contains(id) else { return }
        loadOrder.append(id)
    }

    /// 在并发上限内从队列取出槽位启动 load；播放页 buffering 时把并发压到 1。
    private func pumpLoads() {
        let limits = configuration.limits(for: currentTier)
        var concurrentCap = limits.maxConcurrentLoads
        if isPlayingBuffering {
            concurrentCap = min(concurrentCap, 1)
        }
        if limits.maxPreloadCount == 0 || concurrentCap == 0 {
            return
        }

        let loadingCount = slots.values.filter { $0.state == .loading }.count
        var available = max(0, concurrentCap - loadingCount)
        guard available > 0 else { return }

        var index = 0
        while index < loadOrder.count, available > 0 {
            let id = loadOrder[index]
            index += 1
            guard let slot = slots[id] else { continue }
            if slot.state == .loading || slot.state == .ready { continue }
            startLoad(slot)
            available -= 1
        }
    }

    /// 重置达标标记并 `load` 媒体。
    private func startLoad(_ slot: Slot) {
        slot.didSatisfyTarget = false
        slot.bufferedTime = 0
        updateSlotState(slot, .loading)
        slot.session.load(slot.item.media)
    }

    // MARK: - 私有：事件

    /// 处理单槽 Session 事件：失败出队；缓冲进度用于判定达标。
    private func handleSlotEvent(_ slot: Slot, _ event: PlayerEvent) {
        let limits = configuration.limits(for: currentTier)
        let target = limits.targetBufferDuration

        switch event {
        case .stateChanged(let state):
            switch state {
            case .failed:
                updateSlotState(slot, .failed)
                loadOrder.removeAll { $0 == slot.id }
                pumpLoads()
            case .ready, .paused:
                // ready 后若缓冲已够则标 ready；否则等 buffered
                evaluateSatisfaction(slot, target: target)
            case .loading, .buffering:
                if slot.state != .ready {
                    updateSlotState(slot, .loading)
                }
            default:
                break
            }

        case .buffered(let time), .preloadSatisfied(let time):
            slot.bufferedTime = time
            evaluateSatisfaction(slot, target: target)

        default:
            break
        }
    }

    /// 缓冲达到目标后 pause 稳住首帧，标 ready 并腾出并发名额。
    private func evaluateSatisfaction(_ slot: Slot, target: TimeInterval) {
        guard !slot.didSatisfyTarget else { return }

        // 目标为 0：ready / paused 即视为满足；否则看缓冲秒数
        let reached: Bool
        if target <= 0 {
            switch slot.session.state {
            case .ready, .paused:
                reached = true
            default:
                reached = false
            }
        } else {
            reached = slot.bufferedTime >= target || slot.session.bufferTime >= target
        }
        guard reached else { return }

        slot.didSatisfyTarget = true
        // 显式 pause，避免个别内核在 ready 后误起播
        slot.session.pause(reason: .buffering)
        updateSlotState(slot, .ready)
        loadOrder.removeAll { $0 == slot.id }
        pumpLoads()
    }

    /// 更新槽位态并回调。
    private func updateSlotState(_ slot: Slot, _ state: PlayerPreloadSlotState) {
        slot.state = state
        onSlotStateChanged?(slot.id, state)
    }
}
