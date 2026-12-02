# 播放引擎选型指南

本文说明 **何时用 AVPlayer、何时考虑 IJK / 其它引擎**，以及常见格式与协议的适配倾向。  
默认结论：**优先 AV**；只有 AV 明显搞不定时，再为特定片源换引擎。

相关代码：

- 协议：`PlayerEngine`
- 默认实现：`AVPlayerManager`
- 会话：`PlayerSession`（业务只依赖 Session，不绑死具体引擎）

---

## 1. 总览

| 引擎 | 定位 | 包体积 / 维护 | 系统能力（PiP / 锁屏 / AirPlay） |
|---|---|---|---|
| **AVPlayer** | iOS 默认首选 | 低 | 好 |
| **IJK / FFmpeg 系** | 兼容性补丁、部分直播协议 | 高 | 弱 / 需自接 |
| **厂商直播 SDK** | 低延迟直播、连麦、弱网调度 | 中～高 | 视厂商 |
| **VLC 等广谱播放器** | 本地「什么都想播」 | 高 | 弱 |
| **MockEngine** | 单测 / 验证协议可插拔 | — | — |

经验法则：

1. 片源是正规 CDN 点播（HLS / HTTPS MP4）→ **只用 AV**
2. 要系统 PiP、锁屏控制、省电 → **尽量 AV**
3. AV 播不了或失败率高 → 再评估 **IJK**
4. 超低延迟直播 / 连麦 → 看 **厂商 SDK**，别先用 IJK 硬扛
5. 只为验证可插拔 → 用 **Mock**，不必上 IJK

---

## 2. 什么时候用 AV 合适

适合绝大多数 App 的点播、短视频、信息流：

- 协议与封装以系统支持为主（见下文格式表）
- 需要与系统音频会话、画中画、Now Playing、后台播放配合
- 关注耗电、发热、包体积与上架成本
- 团队以业务 UI / 列表策略为主，不想养一套 demux

在本库中的含义：继续使用默认 `AVPlayerManager`，通过 `PlayerConfiguration` 调策略即可。

---

## 3. 什么时候考虑 IJK（或同类 FFmpeg 播放器）

仅在出现明确痛点时考虑，并建议做成 **可选 subspec**，不要进默认 Source：

| 场景 | 说明 |
|---|---|
| 奇怪封装 / 残缺文件 | 非标 MP4、坏索引、冷门 container |
| AV 弱支持的直播协议 | 如 RTMP；部分 RTSP |
| 软解兜底 | 老设备硬解失败、特殊编码 Profile |
| 历史包袱 | 现网已是 IJK，迁移期双引擎并存 |
| 需深度自控缓冲 | 自管 demux / 缓冲策略（代价：耗电、发热） |

成本提醒：

- 依赖 `IJKMediaFramework`（或自编译），体积与 CI 变重
- 与系统 PiP / AirPlay / Now Playing 集成差一截
- 行为（ready / buffering / ended）必须与 AV 对齐回归

---

## 4. 其它引擎何时看

| 类型 | 典型何时考虑 |
|---|---|
| **AV + FairPlay** | 正规 DRM 点播（优先官方方案） |
| **云厂商直播 SDK** | 毫秒～秒级低延迟、连麦、SEI、弱网调度 |
| **VLCKit 等** | 本地文件格式极杂、工具型「全能播放器」 |
| **自研渲染管线** | 强同步、特效、游戏向（成本最高） |

对本库的建议：

- 默认 Source：**仅 AV**
- IJK：可选 subspec（有片源痛点再做）
- 厂商 SDK：业务侧适配成 `PlayerEngine`，一般不塞进默认库

---

## 5. 格式 / 协议对照（选型速查）

> 下表是工程经验向的「倾向」，不是绝对能力声明。同一格式也可因编码参数、封装是否规范而有差异。  
> 「优先 AV」= 默认用 AV；「可考虑 IJK」= AV 失败或体验差时再换。

### 5.1 点播常见封装

| 格式 / 封装 | 优先引擎 | 备注 |
|---|---|---|
| **MP4**（H.264 / H.265 + AAC） | AV | 最常见；规范文件 AV 即可 |
| **MOV** | AV | 系统原生友好 |
| **M4V** | AV | 同 MP4 家族 |
| **HLS / m3u8** | AV | iOS 点播首选协议 |
| **TS**（单独文件） | AV 或 IJK | 规范 TS 可走 AV；异常切片常需 IJK |
| **FLV** | IJK / 厂商 | AV 基本不作为通用点播方案 |
| **MKV / WebM** | IJK / VLC | AV 支持面窄，不要默认承诺 |
| **AVI / WMV / RMVB** | IJK / VLC | 工具型场景；正式 App 少见 |
| **残缺 / 非标 MP4** | IJK | moov 后置异常、索引损坏等 |

### 5.2 编码

| 编码 | 优先引擎 | 备注 |
|---|---|---|
| **H.264 (AVC)** | AV | 兼容性最好 |
| **H.265 (HEVC)** | AV | 注意设备与系统版本；版权与档位 |
| **AAC 音频** | AV | 默认组合 |
| **VP8 / VP9 / AV1** | 视系统与封装 | 不要默认承诺；必要时 IJK/VLC/厂商 |
| **冷门音频（AC3 等）** | IJK / VLC | 视业务是否必须 |

### 5.3 传输 / 直播协议

| 协议 | 优先引擎 | 备注 |
|---|---|---|
| **HTTPS 渐进下载** | AV | 普通 MP4 点播 |
| **HLS 直播 / 点播** | AV | 常规直播也常用 HLS |
| **DASH** | 视方案 | 系统原生弱；多走自研或第三方 |
| **RTMP** | IJK / 厂商 | AV 不适合作为主方案 |
| **RTSP** | IJK / 厂商 | 监控类常见；兼容性看实现 |
| **WebRTC** | 厂商 / 专用 SDK | 超低延迟连麦；不是 IJK 主场 |
| **本地 file://** | AV | 系统能解的封装优先 AV |

### 5.4 产品能力 vs 引擎

| 产品能力 | 更合适的引擎 |
|---|---|
| 系统画中画 PiP | AV |
| 锁屏 / 控制中心 Now Playing | AV |
| AirPlay | AV |
| 省电长续航列表刷视频 | AV |
| 播「什么格式都有」的用户本地文件 | IJK / VLC |
| 监控 RTSP | IJK / 厂商 |
| 连麦 / 实时互动 | WebRTC 或厂商直播 SDK |

---

## 6. 和本库架构怎么接

```text
业务 / Demo
    └─ PlayerSession（状态唯一真相）
            └─ PlayerEngine（协议）
                    ├─ AVPlayerManager      ← 默认
                    ├─ IJKPlayerManager     ← 可选，未来 subspec
                    ├─ VendorEngine 适配     ← 业务注入
                    └─ MockPlayerEngine     ← 测试
```

推荐做法：

- **按媒体选引擎**，而不是「整个 App 永久绑死一个」
- UI（`PlayerControlView`）、列表（`ListPlaybackManager`）、全屏（`LandscapeRotationManager`）继续共用
- 新增引擎时只实现 `PlayerEngine`，用现有 Session 单测对齐状态语义

示例（示意）：

```swift
func makeEngine(for media: PlayerMedia) -> PlayerEngine {
    // 按 URL / 业务类型决策；默认 AV
    if media.url.scheme == "rtmp" {
        // return IJKPlayerManager()  // 有 subspec 后再打开
    }
    return AVPlayerManager()
}

let engine = makeEngine(for: media)
let session = PlayerSession(engine: engine)
session.load(media)
```

---

## 7. 决策清单（可打印）

接入一段新媒体前，按顺序问：

- [ ] 是否为 **HLS 或 HTTPS MP4/MOV**？→ 是则 **AV**
- [ ] 是否强依赖 **PiP / 锁屏 / AirPlay / 省电**？→ 是则 **尽量 AV**
- [ ] 用 AV 是否已验证可稳定播放？→ 是则 **保持 AV**
- [ ] 是否 RTMP / 残缺封装 / AV 明确失败？→ 评估 **IJK**
- [ ] 是否超低延迟直播或连麦？→ 评估 **厂商 SDK / WebRTC**
- [ ] 是否仅本地测协议？→ **MockEngine**

---

## 8. 当前仓库状态

| 项 | 状态 |
|---|---|
| `PlayerEngine` 协议 | 已有 |
| `AVPlayerManager` | 默认 Source 已有 |
| IJK 实现 | 未纳入默认编译；有历史代码在 `Legacy`，**暂不恢复除非业务点名** |
| MockEngine | `Example/Tests` 已有，用于状态机单测 |

**结论**：文档先对齐认知；没有「AV 搞不定的片源」之前，不必急着实现 IJK。

---

## 9. 修订记录

| 日期 | 说明 |
|---|---|
| 2026-12-02 | 初版：AV / IJK / 其它引擎与格式对照 |
