# ZHHPlayer
面向 iOS 的 Swift 播放器框架：基于 AVPlayer，使用强类型播放会话、独立渲染托管与列表管理器。

- **库**：`PlayerSession` 管理状态，`PlayerHost` 管理 `videoView` 归属，`ListPlaybackManager` 管理列表自动播放；应用内小窗用 `SmallFloatWindowManager`，系统画中画用 `PictureInPictureManager`
- **预加载**：`PlayerPreloadPool` 跟焦预载「当前之后」约 5 条 × 约 5 秒，`promote` 移交 Session 保留首帧 → [Docs/FeedPreload.md](Docs/FeedPreload.md)
- **网络**：`ZHHNetworkPathMonitor`（NWPath + 蜂窝制式）为全家桶统一网络能力
- **内核**：默认提供 `AVPlayerManager`；可通过 `PlayerEngine` 接入其他内核
- **UI**：控制栏不属于播放内核；业务方可订阅 `PlayerEvent` 构建长视频或短视频交互
- **选型**：何时用 AV / IJK / 其它引擎，以及格式对照 → [Docs/EngineSelection.md](Docs/EngineSelection.md)

## 安装

当前版本：`1.0.0`。

### CocoaPods

```ruby
pod 'ZHHPlayer', '1.0.0'
```

### Swift Package Manager

Xcode → File → Add Package Dependencies，填入：

`https://github.com/yue5yueliang/ZHHPlayer.git`

选版本 `1.0.0`（可用 `Up to Next Major`）。

或在 `Package.swift`：

```swift
.package(url: "https://github.com/yue5yueliang/ZHHPlayer.git", from: "1.0.0")
```

## 快速开始

```swift
let session = PlayerSession(engine: AVPlayerManager())
let host = PlayerHost(session: session)
host.attach(to: containerView)
session.load(PlayerMedia(url: url))
```

### 竖滑预加载（节选）

```swift
let pool = PlayerPreloadPool()
// 停稳后：先 promote，再刷「当前之后」窗口（不含当前）
if let promoted = pool.promote(id: vid) {
    host.replaceSession(promoted)
    host.attach(to: containerView)
    promoted.play()
} else {
    session.load(media)
    session.play()
}
pool.updateWindow(items: upcomingItems) // [PlayerPreloadItem]
```

## 宿主集成契约（全屏旋转）

使用 `LandscapeRotationManager` 时必须满足：

1. **AppDelegate 转发方向查询**（推荐一键 API）：

```swift
func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
    LandscapeRotationManager.resolveSupportedInterfaceOrientations(for: window)
}
```

2. **同时只允许一个活跃全屏会话**：先 `exit()` 再对另一个实例 `enter()`；重复 `enter` 会被拒绝。
3. **发起页建议锁定竖屏**：`supportedInterfaceOrientations = .portrait`，由管理器的横屏 Window 接管全屏方向。

可用 `LandscapeRotationManager.hasActiveFullscreenSession` 做调试判断。
