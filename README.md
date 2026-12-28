# AuraIsland

**An ultra-lightweight, pure native macOS Dynamic Island engineered in SwiftUI & AppKit — zero third-party dependencies, `0.0%` idle CPU, `0 /s` steady idle wakeups, `~16 MB` cold-idle memory (`3` threads), E-Core adaptive audio spectrum, Low Power Mode support, and 120fps zero-flicker hardware-notch morphing.**

一款追求极致轻量、低功耗与高颜值的纯原生 **SwiftUI + AppKit** macOS 刘海屏灵动岛应用（零第三方依赖），集成**实时音乐播控与音频波形、待办清单、文件暂存台与隔空投送、系统监控与快捷控制**四大功能舱；在 Apple Silicon MacBook 上实测**静置 CPU `0.0%`、稳态唤醒 `0 /s`、冷启动内存 `~16 MB`（仅 3 线程）**，不阻挡音乐播放器进入 App Nap，息屏/锁屏全链路挂起；内置 **6 套材质、光影、圆角与仪表风格联动的工业级主题**（默认 **液态钛银 · Titanium Glass**），并自动兼容无刘海外接显示器。

---

## Performance & Efficiency · 性能与低功耗架构

> 常驻桌面顶部的工具应当「存在感为零，需要时瞬时响应」。AuraIsland 从事件监听、媒体同步、音频分析到 SwiftUI / CoreAnimation 渲染管线均按常驻低功耗标准设计：

| 指标（Apple Silicon macOS 实测） | 静置收起态 | 音乐播放收起态 | 架构实现 |
| :--- | :---: | :---: | :--- |
| **CPU 占用** | **`0.0%`** | **`~0.5%–0.9%`** | 零空闲 `TimelineView`、零空转定时器、按需唤醒 |
| **空闲唤醒 (`IDLEW`)** | **`0 /s`** *(稳态)* | **`1–2 /s`** | 事件驱动推送、暂停零轮询（放行播放器 App Nap）、Timer Coalescing |
| **内存 / 线程 (`MEM` / `#TH`)** | **`~16 MB` / `3` 线程** *(冷静置)* | **`~30–35 MB`** | 单份有界 LRU 降采样封面缓存、CoreAudio 按需挂载、零第三方框架 |
| **低电量 & 息屏 / 锁屏** | **`0` 后台任务** | **自动降档 / 全链路挂起** | 低电量自动降频 `12 Hz` 单路 FFT 关阴影；息屏/锁屏全链路挂起 6 大子系统 |

### 关键工程优化

- **事件驱动替代高频轮询**：
  - **媒体同步**：通过 `DistributedNotificationCenter` 实时接收并直接解析 Apple Music / Spotify 通知 `userInfo`，收起态切歌与暂停近乎零 AppleScript IPC；**暂停/空载时彻底停止周期性 AppleScript 轮询**，不阻挡 Music / Spotify 进入系统 App Nap；播放时仅作稀疏兜底校验（展开进度条可见 `10s`、收起播放按预计剩余时长最长 `45s`），且全部在后台串行队列 + `autoreleasepool` 中完成；专辑封面直接降采样至 ≤256px 后单份写入有界 `NSImage` LRU 缓存（无重复编解码）。
  - **电源与电量**：通过原生 IOKit `IOPSNotificationCreateRunLoopSource` 接收插拔与电量变化推送（息屏/锁屏时自动摘除 RunLoop Source），收起态与非系统页零轮询；仅在打开「系统」页时按 `1.5s`（含 150ms coalescing tolerance）采样 Mach CPU/内存。
  - **音量监听与控制**：纯原生 CoreAudio 属性监听（零 AppleScript、零 IPC 卡顿），仅在打开「系统」页且亮屏时按需挂载，离开页面或息屏自动释放。
- **低开销实时音频频谱**：
  - CoreAudio ProcessTap（macOS 14.2+）音频回调只做无阻塞预分配内存拷贝，专用 `.utility`（能效核优先）串行队列通过 `Accelerate` `vDSP.FFT` 按场景动态分档计算：展开/轻预览 `24 Hz` 立体声、收起态 `16 Hz` 单路（算力降 ~67%）、macOS 低电量模式自动降档至 `12 Hz` 单路并关闭阴影，切换无需重建 Tap。
  - 频谱渲染层基于 AppKit `CAGradientLayer`，仅提交高度实际发生变化的柱子，上升/回落分事务设置时长，发光柱显式维护 `shadowPath` 消除离屏 alpha 模糊。
- **120fps 零闪烁与零冗余离屏渲染**：
  - 透明 `NSPanel` 常驻固定画布尺寸、外壳描边与环境光保持常驻视图身份（静置置 `opacity = 0` 由 CoreAnimation 自动跳过），彻底避免展开首帧裁切、WindowServer 重建 backing store 及外框闪现。
  - 顶部纯黑刘海隔离采用 `#000000 -> .clear` 直接叠加，极光描边将顶部透明过渡直接合入渐变 stops，海岸边缘羽化使用单次 `Canvas` 合成，省去整岛离屏 `.mask` 与嵌套遮罩；系统曲线与博朗 16 刻度表盘均采用单层 `Canvas` 绘制。
  - 悬停检测与 WindowServer 点击穿透（`ignoresMouseEvents`）走缓存几何快路径，全局事件合并为单一监听并在息屏/锁屏自动暂停；顶部非文件拖拽对 `.drag` 剪贴板 XPC 做 `150ms` 节流，普通点击桌面任意位置绝不触发剪贴板 XPC。
- **精细化 SwiftUI 刷新隔离**：
  - 播放进度 `elapsedTime`、进度条悬停/拖拽、音量滑动、顶栏按钮悬停、待办输入草稿、系统遥测均隔离在独立叶视图内，高频交互与定时刷新绝不穿透触发 `IslandStateStore` 或整个展开页重绘。
  - 静态复杂图形（海岸背景、封面山景、系统曲线、主题色球）实现 `Equatable` 跳过无效 diff；待办与暂存列表均采用 `LazyVStack`，文件图标与冷启动暂存恢复全部在后台线程完成；海岸动画无操作 3 秒自动暂停并保持当前帧。
  - 息屏或锁屏时全链路挂起音频 Tap、媒体同步、指标采样、CoreAudio 音量监听、IOKit 电源 RunLoop Source 与全局事件监听，唤醒后无感恢复。

---

## Multi-Theme Showcase · 6 套主题风格实景预览

| 液态钛银 · Titanium Glass *(含岛内实时换肤栏)* | 博朗机械 · Braun Hardware *(表盘刻度 & 示波器网格)* |
| :---: | :---: |
| ![Titanium Glass](assets/screenshots/01_theme_titanium_media_dock.png) | ![Braun Hardware](assets/screenshots/02_theme_braun_system.png) |

| 冰川极光 · Glacier Aurora *(北欧通透冷光)* | 京都墨玉 · Kyoto Ink *(东方墨韵 & 待办清单)* |
| :---: | :---: |
| ![Glacier Aurora](assets/screenshots/03_theme_glacier_media.png) | ![Kyoto Matcha](assets/screenshots/04_theme_kyoto_todo.png) |

| 午夜线性 · Midnight Linear *(暂存台 & 隔空投送)* | 丝绒玫瑰 · Velvet Rose *(高定黑曜柔粉)* |
| :---: | :---: |
| ![Midnight Linear](assets/screenshots/05_theme_cobalt_shelf.png) | ![Velvet Rose](assets/screenshots/06_theme_rose_media.png) |

| 液态钛银 · 系统控制舱 (System & Controls) | 收起齐平双翼 (Collapsed Notch Fusion) |
| :---: | :---: |
| ![Titanium System](assets/screenshots/07_titanium_system.png) | ![Collapsed](assets/screenshots/09_collapsed_titanium.png) |

| 液态钛银 · 选择播放器 | 冰川极光 · 无刘海屏换肤 |
| :---: | :---: |
| ![Idle player](assets/screenshots/10_titanium_idle.png) | ![External display](assets/screenshots/11_glacier_external.png) |

音乐页优先显示播放器提供的专辑封面。缺少封面时，SwiftUI 会根据当前主题和曲目绘制月夜山景。没有曲目时，海岸插画随主题和本地时间切换。每天 06:00 至 18:00 显示日光与飞鸟，其余时间显示月光与灯塔。

### 刘海定位与播放波形

- 多屏时优先使用有物理刘海的屏幕。切换桌面时，灵动岛通过动态加载的 SkyLight 私有接口固定在独立浮层中不随桌面滑动（不可用时自动回退至 AppKit 跨桌面浮窗），并在拖入文件时自动启用用户空间透明接收层以确保暂存台与隔空投送稳定接管系统拖放。
- 在 macOS 14.2 及以上版本，首次播放时请允许系统音频采集。波形仅分析当前播放器的输出，音频不落盘、不上传。暂停、切到其他功能页或开启「减少动态效果」时停止分析。没有权限时波形静止。
- 收起时的七根波形柱同时响应人声和伴奏。按频段分别跟踪近期峰值，让轻声段落也有明显起伏，静音时回落。

### 展开后可以试试

- 在触控板上双指横滑，边缘图标亮起后松手即可切页。短滑会回弹，滑到首尾会停住。编辑待办或拖文件时暂停切页。
- 把指针移到支持跳转的歌曲进度条上查看时间。点击或拖动松手后跳转，移开指针即可取消悬停预览。
- 没有曲目时，点击右半边海面，白天会惊起飞鸟，夜晚会划过流星。夜间上下移动指针还可以引导灯光。海岸动画在无操作 3 秒后停留在当前画面，重新移入右半边或点击即可继续。
- 从空白处向上拖动，底部短线亮起后松手收起。打开 macOS「辅助功能 → 显示 → 减少动态效果」后，海岸、频谱和边缘光效保持静止，仍可横滑切页。

---

## Highlights · 核心特性

- **6 Curated Industrial Themes · 6 套全链路联动主题风格**
  - **液态钛银 (`Titanium Glass`)**：Apple Pro / visionOS 风格，纯净黑曜钛灰、极细光学折边与底部焦散反光。
  - **博朗机械 (`Braun Hardware`)**：Dieter Rams / Teenage Engineering 工业极简，哑光炭黑 + 信号橙 `#FF5C1A`、更锐利的机械切角、硬朗柱状频谱，以及专属的 **16 刻度腕表表盘** 与 **示波器网格**。
  - **冰川极光 (`Glacier Aurora`)**：深海极夜蓝基底 + 通透冰青微光玻璃，清冽轻盈。
  - **京都墨玉 (`Kyoto Ink`)**：黛墨松烟底色 + 和纸暖白文字 + 青瓷玉绿与香槟金点缀，温和护眼。
  - **午夜线性 (`Midnight Linear`)**：Linear / Raycast 极客暗黑风格，电光靛紫到冰蓝棱镜高光。
  - **丝绒玫瑰 (`Velvet Rose`)**：高定黑曜石 + 极克制的香槟玫瑰微光。
  - **一键实时换肤**：点击展开态右上翼「双色主题圆球」呼出岛内悬浮胶囊主题栏，直接覆盖在任意功能页上方实时预览；按住 `⌥ Option` 点击圆球可无感快速轮换；亦可从菜单栏随时切换并自动持久化。

- **True Hardware-Notch Integration · 物理刘海无缝融接**
  - Dynamically measures the real display notch via `NSScreen.safeAreaInsets.top` and `auxiliaryTopLeftArea` / `auxiliaryTopRightArea`, keeping zero UI pixels occluded behind the camera housing.
  - Pure `#000000` top bezel fusion with `AuraIslandPanel.constrainFrameRect(_:to:)` flush-anchored to `screen.frame.maxY`.
  - True WindowServer-level click-through (`ignoresMouseEvents` dynamically synced to strict visible island bounds, `canBecomeKey = false`) so clicks around the notch never get swallowed.

- **120fps Liquid Spring Morphing · 液态丝滑交互动效**
  - Single persistent `NotchIslandShape` + open `NotchIslandRimShape` (zero top seam line) with locked intrinsic child layout frames to eliminate text reflow and control jitter during spring transitions.
  - Single-source hysteresis hover tracking (`35ms` entry / `220ms` collapse), 360° directional liquid rubber-band pull, and zero background `TimelineView` idle spin.

- **Daily-Driver Mac Utilities · 日常高频功能舱**
  - **Silent Idle & Real Media Sync（默认静音待机 & 真实媒体同步）**：无播放时隐形贴合刘海；支持 Apple Music / Spotify 真实专辑封面提取、拖拽进度条实时时间戳预览，兼容网易云音乐 / QQ 音乐与原生媒体键播控。
  - **To-Do List（待办清单）**：主题联动进度环、`全部 / 未完成` 筛选、单击即刻唤起输入法录入待办（仅输入时临时启用键盘焦点，不抢占其他窗口）、重要旗标置顶、`UserDefaults` 持久化与一键清理已完成。
  - **Drag-In & Drag-Out File Shelf + AirDrop（文件暂存台 & 隔空投送）**：支持多文件拖入、多选勾选、原生 AppKit 批量拖出（`NSDraggingSession`）到微信/邮件/访达、一键批量复制（`⌘V`）以及专属三环雷达隔空投送区。
  - **System HUD & Quick Controls（系统监控与快捷控制）**：实时电量环、CPU / 内存渐变曲线、原生 CoreAudio 零卡顿弹性音量滑块与静音、IOKit 保持亮屏（防休眠）开关、自动收起灵动岛的区域快捷截屏，以及真实插拔电源 / 低电量自动 HUD。
  - **Desktop Integration（桌面级集成）**：全局快捷键 **`⌥ + Space`**（原生 Carbon 热键，免辅助功能权限）、常驻菜单栏图标（`LSUIElement = true`，不占 Dock）、`SMAppService` 开机自动启动。

---

## Requirements · 环境要求

- macOS 14.0+ (Apple Silicon / Intel)
- Swift 5.10+ / Xcode Command Line Tools (`xcode-select --install`)

---

## Build & Install · 编译与安装

```bash
git clone https://github.com/2028457177/AuraIsland.git
cd AuraIsland

# Build Release binary and bundle dist/AuraIsland.app
./scripts/build_app.sh

# Launch immediately
open dist/AuraIsland.app
```

To install into `/Applications` for daily use (and enable Launch at Login from the menu bar):

```bash
cp -R dist/AuraIsland.app /Applications/
open /Applications/AuraIsland.app
```

### Shortcuts & Controls · 快捷操作

- **Hover notch**：鼠标滑到顶部刘海自动液态展开，移开自动收回
- **`⌥ + Space`**：在任意应用中全局展开 / 收起灵动岛
- **右上翼主题圆球**：单击展开/收起岛内实时换肤栏；`⌥ + 单击` 快速轮换下一套主题
- **悬停仅轻预览**：在菜单栏中启用后，悬停可查看播放进度、暂停或切歌。没有曲目时可直接打开音乐、待办、暂存和系统页。
- **Menu Bar Icon**：展开/收起、固定显示、外观主题风格、保持亮屏、区域截屏、悬停仅轻预览、开机自动启动、退出（`⌘Q`）

---

## Project Structure · 目录结构

```text
AuraIsland/
├── AGENTS.md                              # Development handbook & performance/rendering guardrails
├── DESIGN.md                              # Multi-theme visual architecture & notch geometry spec
├── Package.swift                          # SwiftPM manifest (macOS 14+, zero third-party deps)
├── scripts/build_app.sh                   # Release build + AppIcon.icns + .app bundler
└── Sources/DynamicIsland/
    ├── App/DynamicIslandApp.swift         # Entrypoint, menu bar delegate, sleep/lock lifecycle, snapshot CLI
    ├── Design/                            # 6-Theme DesignTokens & Animatable NotchShape
    ├── Backend/                           # WindowController, IslandOverlaySpace, FileDropOverlay, MediaMonitor,
    │                                      # AudioSpectrumEngine, PlaybackMeter, SystemMetricsService, SystemControlService, ShelfStore, TodoStore
    ├── Motion/                            # IslandStateStore, IslandPhysics, PlaybackSpectrum, TabSwipe, AmbientGlow
    └── Views/                             # Persistent root shell, Peek/Expanded/Collapsed views, tabs & coastal scenes
```

---

## License

MIT License — see [LICENSE](LICENSE).
