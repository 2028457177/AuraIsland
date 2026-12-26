# AuraIsland

**A bespoke, native macOS Dynamic Island crafted in SwiftUI & AppKit — featuring the signature _Midnight Rose_ liquid-obsidian aesthetic and true hardware-notch integration.**

一款基于原生 SwiftUI + AppKit 打造的 macOS 刘海屏灵动岛应用，采用唯一旗舰 **「暗夜玫瑰 · Midnight Rose」** 液态黑曜石美学，专为 Apple Silicon MacBook 刘海屏（动态实测物理刘海尺寸，无刘海外接屏自动降级）深度适配。

---

## Visual Preview · 实景预览

| 音乐控制舱 (Media) | 待办清单 (To-Do) |
| :---: | :---: |
| ![Media](assets/screenshots/03_expanded_media.png) | ![Todo](assets/screenshots/04_expanded_todo.png) |

| 文件暂存台 (File Shelf) | 系统控制与快充 HUD (System & Controls) |
| :---: | :---: |
| ![Shelf](assets/screenshots/05_expanded_shelf.png) | ![System](assets/screenshots/06_expanded_system_controls.png) |

| 拖文件双选：暂存台 / 隔空投送 (Dual Drop & AirDrop) | 收起齐平双翼 (Collapsed Wings) |
| :---: | :---: |
| ![AirDrop](assets/screenshots/08_drag_airdrop.png) | ![Collapsed](assets/screenshots/01_collapsed.png) |

---

## Highlights · 核心特性

- **True Hardware-Notch Integration · 物理刘海无缝融接**
  - Dynamically measures the real display notch via `NSScreen.safeAreaInsets.top` and `auxiliaryTopLeftArea` / `auxiliaryTopRightArea`, keeping zero UI pixels occluded behind the camera housing.
  - Pure `#000000` top bezel fusion with `AuraIslandPanel.constrainFrameRect(_:to:)` flush-anchored to `screen.frame.maxY`.
  - True WindowServer-level click-through (`ignoresMouseEvents` dynamically synced to strict visible island bounds, `canBecomeKey = false`) so clicks around the notch never get swallowed.

- **120fps Liquid Spring Morphing · 液态丝滑交互动效**
  - Single persistent `NotchIslandShape` + open `NotchIslandRimShape` (zero top seam line) with locked intrinsic child layout frames to eliminate text reflow and control jitter during spring transitions.
  - Single-source hysteresis hover tracking (`35ms` entry / `220ms` collapse), top-welded downward elastic pull, and zero background `TimelineView` idle spin.

- **Daily-Driver Mac Utilities · 日常高频功能舱**
  - **Silent Idle & Real Media Sync（默认静音待机 & 真实媒体同步）**：无播放时隐形贴合刘海；支持 Apple Music / Spotify 真实专辑封面提取，兼容网易云音乐 / QQ 音乐与原生媒体键播控。
  - **To-Do List（待办清单）**：内置玫瑰粉进度环、`全部 / 未完成` 筛选、单击即刻唤起输入法录入待办（仅输入时临时启用键盘焦点，不抢占其他窗口）、重要旗标置顶、`UserDefaults` 持久化与一键清已完成；全部完成时弹出横向等高庆祝通知。
  - **Drag-In & Drag-Out File Shelf（文件暂存台）**：支持真实文件拖入、重启持久化、系统图标/缩略图预览、直接拖出（`.onDrag`）到微信/邮件/访达、一键复制文件（`⌘V`）与访达定位。
  - **System HUD & Quick Controls（系统监控与快捷控制）**：实时电量环、CPU / 内存渐变曲线、原生 CoreAudio 零卡顿音量滑块与静音、IOKit 保持亮屏（防休眠）开关、自动收起灵动岛的区域快捷截屏，以及真实插拔电源 / 低电量自动 HUD。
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
- **Menu Bar Icon (`✦`)**：固定显示、保持亮屏、区域截屏、专注提示音、悬停仅轻预览、开机自动启动、退出（`⌘Q`）

---

## Project Structure · 目录结构

```text
AuraIsland/
├── DESIGN.md                              # Midnight Rose visual & notch geometry spec
├── Package.swift                          # SwiftPM manifest (macOS 14+)
├── scripts/build_app.sh                   # Release build + AppIcon.icns + .app bundler
└── Sources/DynamicIsland/
    ├── App/DynamicIslandApp.swift         # Entrypoint, menu bar delegate, snapshot CLI
    ├── Design/                            # DesignTokens & Animatable NotchShape
    ├── Backend/                           # MediaMonitor, SystemMetrics, SystemControl, WindowController
    ├── Motion/                            # IslandPhysics, AudioVisualizer, AmbientGlow, StateStore
    └── Views/                             # SwiftUI island shell, tabs, HUD, snapshot canvas
```

---

## License

MIT License — see [LICENSE](LICENSE).
