# AuraIsland 项目开发手册（智能体必读）

> **强制要求**：任何智能体或开发者在修改本项目代码前，**必须先完整阅读本手册**，并结合 [DESIGN.md](DESIGN.md)（视觉与几何规范）与 [README.md](README.md)（功能说明）理解现有约束，再动手改动。

---

## 1. 项目概览与架构职责

AuraIsland 是一款纯原生 **SwiftUI + AppKit** macOS 14+ 刘海屏灵动岛应用（SwiftPM 构建，无第三方依赖）。核心代码全部位于 `Sources/DynamicIsland/`：

| 目录 | 文件 | 职责边界 |
| :--- | :--- | :--- |
| **App** | `DynamicIslandApp.swift` | 入口、菜单栏 `NSStatusItem`、息屏/锁屏生命周期广播、`--snapshot-dir` 离线 Retina 快照导出器 |
| **Design** | `DesignTokens.swift` | 6 套主题 `IslandTheme`、尺寸矩阵 `IslandLayout`、共享视觉修饰符与 `PrecisionDialTicks` |
| | `NotchShape.swift` | `NotchIslandShape`（可动画实体壳）、`NotchIslandRimShape`（无顶边开口描边）、`SquircleCardShape`、`CapsulePillShape` |
| **Backend** | `WindowController.swift` | `AuraIslandPanel`（无边框非激活浮窗）、WindowServer 点击穿透、全局热键 `⌥+Space`、悬停/拖拽事件监控与缓存几何 |
| | `IslandOverlaySpace.swift` | SkyLight 独立浮层空间隔离层（切换桌面时灵动岛固定不动；动态 `dlopen`，不可用时自动回退） |
| | `FileDropOverlay.swift` | 用户空间透明拖放接收窗（仅在外部文件拖入时临时置顶接管 CoreDrag，平息时隐藏，兼顾切桌面不动与系统级文件拖放） |
| | `MediaMonitor.swift` | Apple Music / Spotify 实时同步（`DistributedNotificationCenter` 推送 + 低频 AppleScript 兜底）、封面降采样 LRU 缓存 |
| | `AudioSpectrumEngine.swift` | CoreAudio ProcessTap（macOS 14.2+）单实例音频采集与主线程帧合并分发 |
| | `PlaybackMeter.swift` | Accelerate `vDSP.FFT` 17 频段立体声能量与自适应峰值追踪 |
| | `SystemMetricsService.swift` | Mach CPU/内存采样、IOKit 电池与插拔事件监听（按可见性分级调度） |
| | `SystemControlService.swift` | CoreAudio 原生音量监听与控制、IOKit 防休眠断言、区域截屏 |
| | `ShelfStore.swift` | 文件暂存台持久化、异步缩略图缓存、批量剪贴板/AirDrop、共享拖拽解析 `ShelfDropLoader` |
| | `TodoStore.swift` | 待办清单持久化与预计算的排序/计数缓存 |
| **Motion** | `IslandStateStore.swift` | 单一状态中枢、模式切换与滞回防抖、子服务事件汇聚与精细化 `objectWillChange` 过滤 |
| | `IslandPhysics.swift` | 弹性曲线、`rubberBandOffset` 与微交互按钮样式 |
| | `AmbientGlowModifier.swift` | 极光描边、单次触发玻璃扫光、柔和环境光晕 |
| | `AudioVisualizerEngine.swift` | 频谱预设与静态/暂停态视图封装 |
| | `PlaybackSpectrum.swift` | AppKit `CAGradientLayer` 实时频谱渲染层 |
| | `TabSwipe.swift` | 触控板双指横滑切页状态机与视觉跟随修饰符 |
| **Views** | `DynamicIslandRootView.swift` | 顶层持久外壳、手势形变、锁定固有尺寸的多态内容层 |
| | `CollapsedIslandView.swift` / `PeekIslandView.swift` / `ExpandedIslandView.swift` | 收起态 / 轻预览态 / 展开态主壳与顶栏 |
| | `MediaTabView.swift` / `TodoTabView.swift` / `ShelfTabView.swift` / `SystemTabView.swift` | 四大功能页 |
| | `CoastalScene.swift` / `InteractiveCoast.swift` / `IslandLandscape.swift` / `ProceduralArtworkView.swift` / `EmptyStateIllustration.swift` / `BatteryGauge.swift` / `TransientHUDView.swift` / `SnapshotGalleryView.swift` | 插画、专辑封面、仪表、通知条与快照画布 |

---

## 2. 工具链与编译环境红线（必看）

1. **禁止使用 `@State` 属性包装器（重要！）**
   - 本项目常在仅安装 **Xcode Command Line Tools**（无完整 Xcode `SwiftUIMacros` 插件）的环境下用 `swift build -c release` 编译。
   - 在 macOS 新版 SDK 中 `@State` 依赖外部宏 `SwiftUIMacros.StateMacro`，直接使用会导致编译失败。
   - **规范**：所有视图私有可变状态必须使用 `@StateObject private var state = SomeLocalState()` + `@MainActor private final class SomeLocalState: ObservableObject { @Published ... }`（`@FocusState`、`@Environment`、`@Namespace`、`@ObservedObject`、`@Binding` 可正常使用）。
2. **构建方式**
   - 始终通过 `./scripts/build_app.sh` 构建并打包 `dist/AuraIsland.app`（脚本会自动签名并将 `NSAudioCaptureUsageDescription` / `NSAppleEventsUsageDescription` 写入 `Info.plist`）。
3. **离线快照兼容性**
   - `ImageRenderer`（`--snapshot-dir`）对 `.drawingGroup()`（Metal 离屏层）与实时动画兼容性有限。任何在快照中出现的视图在 `store.isSnapshotMode == true` 时必须渲染确定性静态画面，且禁止在快照路径上使用 `.drawingGroup()`。

---

## 3. 核心工程红线（禁止破坏的机制）

### 3.1 零闪烁与动画稳定性
- **严禁动态缩扩 `NSPanel` 画布尺寸**：`WindowController` 中的透明 `AuraIslandPanel` 必须常驻 `canvasSize`（`740 × 396 pt`）。静置缩窗 + 展开时异步 `setFrame` 会导致首帧被小窗裁切、WindowServer 重建 backing store 及纵坐标跳变闪烁。
- **外壳装饰层必须常驻视图身份**：`DynamicIslandRootView` 的主体背景渐变、`rimShape` 高光边、极光描边、接触阴影与环境光必须保持常驻身份，静置时仅把 `opacity` 置为 `0`（CoreAnimation 自动跳过 0 透明度层）。**严禁**用 `if` 在展开第 0 帧临时插入外层 `.overlay` / `.background`，否则 SwiftUI 会直接按展开目标尺寸布局导致外框闪现。
- **避免整岛离屏 `.mask`**：顶部刘海纯黑隔离层使用 `#000000 -> .clear` 渐变覆盖在 `#000000` 基底上，与 alpha mask 像素等价但零离屏缓冲；描边渐变直接 `shape.stroke(LinearGradient(...))`，不要先画矩形渐变再 `.mask { shape.stroke(...) }`。
- **内容层锁定固有尺寸**：`ExpandedIslandView` / `PeekIslandView` / `CollapsedIslandView` 必须以目标固定尺寸放在 `overlay` 中并由外层 `NotchIslandShape` 裁切，防止弹簧过渡期间文字重排与控件抖动。

### 3.2 窗口行为、点击穿透与焦点
- **绝不抢夺焦点**：`AuraIslandPanel.canBecomeKey` 默认恒为 `false`，仅在 `store.isEditingTodo == true` 时短暂允许键盘焦点，退出编辑或点击岛外必须立即 `resignKey()`。
- **瞬时点击穿透**：`panel.ignoresMouseEvents` 依据 `WindowController` 缓存的严格可见岛矩形瞬时切换，离开可见轮廓 1px 即恢复穿透，不等待收起防抖。
- **避免全局事件 IPC 滥用**：全局 `mouseMoved` 与点击监控必须走缓存 `cachedPanelFrame` 快路径；全局 `leftMouseUp` 若本次并未观测到全局拖拽或文件拖入，**严禁**读取 `NSPasteboard(name: .drag).changeCount`（避免每次普通鼠标点击都触发 `pboard` XPC）。
- **单一悬停权威**：宿主窗口模式下（`usePanelCanvasFrame == true`）禁用根视图 SwiftUI `.onHover`，统一由 `WindowController` 的滞回逻辑驱动。

### 3.3 性能、功耗与低唤醒设计
- **零空闲空转**：静置收起时不应有任何运行中的 `TimelineView`、高频定时器或持续动画。实测静置目标：CPU `~0.0%`、`IDLEW` 唤醒 `0–1/s`（仅播放音乐时维持低唤醒）。
- **息屏 / 锁屏全链路挂起**：新增任何后台轮询、音频 tap 或定时器，必须接入 `DynamicIslandAppDelegate.syncDisplayActiveState()` → `store.setDisplayActive(_:)`，在息屏或锁屏时完全暂停，唤醒后自动恢复。
- **媒体同步**：通过 `DistributedNotificationCenter`（`com.apple.Music.playerInfo`、`com.spotify.client.PlaybackStateChanged`）实时驱动状态变更，AppleScript 轮询仅作低频兜底（展开可见 `4.5s`、收起播放 `12s`、暂停/空闲 `15s`），且所有 AppleScript 与图片解码/降采样必须在后台串行队列完成，并包裹在 `autoreleasepool` 中。
- **音频频谱**：CoreAudio 回调只做无阻塞内存拷贝；FFT 在专用串行队列按 `24 Hz` 运行并通过原子锁合并主线程投递；`PlaybackSpectrum` 仅更新高度变化的柱子，上升/回落分事务设置时长，开启发光时必须同步更新 `shadowPath` 避免每帧离屏 alpha 模糊。
- **SwiftUI 刷新隔离**：
  - 高频变化（`media.elapsedTime`、音量拖动、进度条悬停、顶栏 hover、待办输入草稿、系统 1.5s 遥测）必须隔离在独立子视图中，严禁穿透到 `IslandStateStore.objectWillChange` 或导致整个展开页重绘。
  - 纯展示重绘组件（如 `SparklineAreaChart`、`ProceduralArtworkView`、`IslandLandscape`、`StaticCoastalBackdrop`、`ThemeSwatch`）优先实现 `Equatable` 并调用 `.equatable()`。
- **辅助功能**：完整尊重 `@Environment(\.accessibilityReduceMotion)`，开启「减少动态效果」时停止海岸动画、频谱、扫光与弹性形变。

### 3.4 视觉与隐私边界
- 所有视觉细节（纯黑 `#000000` 顶部融接、`cameraSafeWidth` 死区、6 套主题联动、简体中文文案、`.monospacedDigit()`）必须严格遵守 [DESIGN.md](DESIGN.md)。
- **SkyLight 浮层空间与 CoreDrag 拖放的双窗协同**：主面板 `AuraIslandPanel` 置于 `IslandOverlaySpace` 以保证切换桌面时不随桌面滑动，但 macOS CoreDrag 不会命中私有空间窗口；因此文件拖入接收由位于普通用户空间的透明 `FileDropOverlay` 在 `isDraggingFile == true` 时临时接管（静置时 `orderOut`，零滑动、零闪烁），并将高亮区域同步到 `store.activeDropZone`。
- **文件拖放松手宽限窗口**：全局 `leftMouseUp` 触发 `finishDrag()` 时须保留短暂宽限期（如 `180ms`）再关闭 `isDraggingFile` 与 `FileDropOverlay`，避免早于 CoreDrag 异步 `performDragOperation` 投递而丢弃文件。
- 音频采集仅在内存中实时分析，**严禁落盘、缓存原始音频或发起非专辑封面之外的网络请求**。

---

## 4. 代码组织与协作约定

1. **先读再改，不留双套接口**：改动某模块前先通读该文件及调用方；重构接口时彻底清理旧入口与死代码，避免多个智能体叠加后留下并行的旧参数或未调用的辅助方法。
2. **复用共享能力**：
   - 文件拖拽 `NSItemProvider` 解析统一使用 `ShelfDropLoader.loadFileURLs(from:completion:)`（[ShelfStore.swift](Sources/DynamicIsland/Backend/ShelfStore.swift)）。
   - 博朗 16 刻度表盘统一使用 `PrecisionDialTicks`（[DesignTokens.swift](Sources/DynamicIsland/Design/DesignTokens.swift)）。
   - 系统采样频率切换统一调用 `metrics.setVisibility(isExpanded:isSystemTab:)`，不要通过魔法间隔数字隐式推导模式。
3. **单一职责**：新功能若独立成域（如新的持久化 Store 或系统服务），放入 `Backend/` 独立文件，不要堆进 `SystemMetricsService.swift` 或 `WindowController.swift`。
4. **注释准确**：修改核心机制（如采样率、轮询周期、渲染策略）时同步更新相邻注释与 `README.md` / `DESIGN.md`，不留与实现相悖的过时说明。

---

## 5. 开发完成必做验收清单

每次改动完成后，必须按顺序完成以下验证后再向用户汇报：

1. **Release 编译零错误、零 Swift 警告**
   ```bash
   ./scripts/build_app.sh
   ```
2. **27 张离线 Retina 快照全部生成成功，并对受影响页面抽检确认无视觉回归**
   ```bash
   ./dist/AuraIsland.app/Contents/MacOS/AuraIsland --snapshot-dir /tmp/auraisland-snapshots
   ```
3. **重启运行并检查资源占用**
   ```bash
   pkill -x AuraIsland || true
   open dist/AuraIsland.app
   ```
   用 `top -l 3 -pid "$(pgrep -x AuraIsland)" -stats pid,command,cpu,mem,threads,idlew,power -s 1` 确认无 CPU 飙高、无异常高频唤醒、无内存暴涨。
4. **关键交互自检**
   - 静置收起 >1 秒后首次展开无闪烁、无裁切、无跳变；连续收放顺滑。
   - 移出灵动岛 1px 立即恢复底层窗口点击；普通点击系统其他应用无卡顿。
   - 播放/暂停/切歌响应及时；刘海屏与无刘海屏（快照校验）布局均无遮挡。
