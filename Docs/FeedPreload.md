# 竖滑跟焦预加载（Feed Preload）

对齐短视频常见体感：当前位置之后预载约 **5 条**，每条大约 **5 秒** 可播缓冲并可出首帧；滑入时 `promote` 复用同一 `PlayerSession`，避免二次 `load` 丢掉缓冲。

## 边界

| 负责 | 不负责 |
|---|---|
| 多路静音预载、窗口截断、弱网降档、promote | 翻页 UI、封面图、进度条皮肤 |
| 网络档位协议 + 库内 NWPath 默认实现 | 强制绑定 App 内监控（可注入覆盖） |

**Pool 窗口 = 当前 index 之后最多 N 条，不含当前。**  
当前正式播放始终是单独的 playing Session（可由 promote 而来）。

## 核心类型

- `PlayerPreloadItem`：`id`（业务 vid）+ `PlayerMedia`
- `PlayerPreloadConfiguration` / `PlayerPreloadTierLimits`：按 `wifi / goodCellular / poorCellular / offline` 配置条数、目标秒数、并发
- `PlayerPreloadNetworkProviding`：档位提供；默认 `PlayerPreloadNetworkPathProvider`（基于库内 `ZHHNetworkPathMonitor`）
- `PlayerPreloadPool`：`updateWindow` / `promote` / `cancel` / `state` / `isPlayingBuffering`

## 推荐接入（竖滑）

```swift
let pool = PlayerPreloadPool()

// 停稳在 currentIndex 后：
if let promoted = pool.promote(id: vid) {
    host.replaceSession(promoted)
    host.attach(to: container)
    promoted.play()
} else {
    session.load(media)
    session.play()
}

let upcoming: [PlayerPreloadItem] = /* currentIndex+1 ... 不含当前 */
pool.updateWindow(items: upcoming)
```

列表场景可挂 `ListPlaybackManager.preloadPool` + `ListPlaybackPreloadDataSource`，在 `play(at:)` 内自动 promote 并刷窗口。

## 网络档位

- 全家桶统一使用库内 `ZHHNetworkPathMonitor`（`NWPathMonitor` + 蜂窝细分）
- 预加载默认 `PlayerPreloadNetworkPathProvider` 已对接该 Monitor；一般无需再注入
- 离线：窗口截为 0，停止新预载

默认限额（可改配置）：

| 档位 | 条数 | 目标缓冲 | 并发 |
|---|---|---|---|
| Wi-Fi | 5 | 5s | 2 |
| 较好蜂窝 | 4 | 5s | 2 |
| 弱蜂窝 | 2 | 3s | 1 |
| 离线 | 0 | 0 | 0 |

## 与封面的关系

主路径展示预加载首帧；封面不是本模块能力。业务可自行决定是否保留 poster 作未就绪 fallback。

## 验收参考

1. 有网快滑后落稳，窗口内条目应明显更快出画（promote 命中时）
2. 加载列表后断网，大约能滑完已预载窗口；再往后可黑屏
3. 单条播完预载秒数后进入 buffering（业务线加载 UI）
4. 当前页 buffering 时预载并发下降（`isPlayingBuffering = true`）
