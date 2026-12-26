# AuraIsland 1.0 — 旗舰视觉与交互设计规范 (Midnight Rose Edition)

> **品牌视觉定位**：**Liquid Obsidian × Midnight Rose（液态纯黑黑曜石 · 暗夜玫瑰）**
> 面向 MacBook 刘海屏（以实测 **MacBook Air M5 `Mac17,4`**：`1710 × 1107 pt @2x`、物理刘海 **`185.0 × 33.5 pt`**、菜单栏 `34.0 pt` 为基准）打造的成熟商业级 macOS 灵动岛应用。单一旗舰视觉语言，克制、深邃、精致、绝不甜腻发俗，并优雅向下兼容外接/无刘海显示器。

---

## 1. 核心美学原则 (Flagship Brand Pillars)

1. **纯黑硬件物理融接 (`#000000` Seamless Bezel Fusion)**
   - 顶部刘海融合区（`0%–24%`）及收起态主体采用严格纯黑 **`#000000` (`IslandColors.hardwareBlack`)**，与 MacBook 物理黑边框和摄像头槽 100% 同色融合。
   - 展开态主体由顶沿纯黑 `#000000` 悄然过渡至极克制的丝绒玫瑰黑曜石纵深（`#080508 → #10080F`），既有高级质感又保持 OLED 级深邃通透。
2. **克制光学玫瑰微光 (Restrained Rose Quartz Specular Glass)**
   - 主粉光系围绕**玫瑰石英粉 (`#FF5E99`) → 樱花丝绒粉 (`#FF94BE`) → 香槟淡粉 (`#FFD6E7`)** 展开，环境光晕则以更深沉的**暗莓微光 (`#B8326A`)** 托底，确保整体拥有高级珠宝/腕表般的冷艳光泽，绝不廉价发粉。
   - 开放轮廓描边 (`NotchIslandRimShape`) 在顶边 `0%–14%` 保持完全透明，仅沿外翼下半部与底部超椭圆曲线柔和折射微光。
3. **物理刘海零遮挡 (`cameraSafeWidth` Guarantee)**
   - 摄像头安全死区：`cameraSafeWidth = hasNotch ? notchWidth + 20 : 0`（MBA M5 为 **`205.0 pt`**）。
   - 收起态高度严格锁定 `notchHeight`（`33.5 pt`），底部与物理刘海底沿 100% 齐平；悬停、通知与功能舱全部严格避开 `205 × 33.5 pt` 物理摄像头区域。
4. **全简体中文苹果级排版 (Native Chinese Editorial Rhythm)**
   - 界面文案 100% 统一为克制地道的苹果风格简体中文（仅保留 `CPU`、`MEM` 等自然硬件缩写与等宽数字），所有倒计时、电量、负载与音量读数强制启用 `.monospacedDigit()` 防止水平跳动。

---

## 2. 暗夜玫瑰色彩体系 (`IslandColors` & `IslandTheme.midnightRose`)

### 2.1 基底与玻璃表面

| Token | 色值 / 透明度 | 用途说明 |
| :--- | :--- | :--- |
| `hardwareBlack` | `#000000` | 物理刘海同源纯黑（收起态主体、顶栏摄像头死区、顶部融接区） |
| `obsidianBase` | `#000000` | 灵动岛顶沿主基底纯黑 |
| `obsidianMid` | `#080508` | 展开态中段丝绒玫瑰底韵黑曜石 |
| `obsidianDeep` | `#10080F` | 展开态底部深邃暗夜玫瑰黑曜石 |
| `obsidianBodyGradient` | `#000000 (0–24%) → #080508 (62%) → #10080F (100%)` | 展开态硬件融接纵深渐变 |
| `obsidianElevated` | `rgba(255, 245, 248, 0.052)` | 内部暖曜石毛玻璃子卡片表面 |
| `obsidianElevatedHover` | `rgba(255, 240, 245, 0.095)` | 子卡片/按钮悬停高亮 |
| `obsidianPressed` | `rgba(255, 232, 240, 0.145)` | 控件按压瞬时反馈 |
| `hairlineSubtle` | `rgba(255, 234, 242, 0.085)` | 内部卡片 `0.75pt` 细微内描边 |
| `hairlineBright` | `rgba(255, 214, 231, 0.24)` | 激活态控件边界高光 |

### 2.2 旗舰暗夜玫瑰光系

| Token | 色值 | 视觉角色 |
| :--- | :--- | :--- |
| `roseQuartz` (`primaryAccent`) | `#FF5E99` | 玫瑰石英粉——核心激活色、主频谱、进度条、激活胶囊 |
| `sakuraVelvet` (`secondaryAccent`) | `#FF94BE` | 樱花丝绒粉——次级渐变柔光、滑块终点、状态徽标 |
| `champagneBlush` (`tertiaryAccent`) | `#FFD6E7` | 香槟淡粉——极细边缘高光、选中态文字与微光点缀 |
| `deepBerryGlow` (`glowColor`) | `#B8326A` | 暗莓微光——底部克制环境光晕、音轨起始深色段 |
| `surfaceTint` | `rgba(255, 94, 153, 0.13)` | 选中 Tab / 激活开关的丝绒玫瑰微底色 |
| `pillBorder` | `rgba(255, 148, 190, 0.34)` | 激活胶囊与高亮卡片微光边界 |

### 2.3 排版与和谐语义色

| Token | 色值 | 用途说明 |
| :--- | :--- | :--- |
| `textPrimary` | `#FAF6F8` | 柔和珍珠白主文字（高对比度且不刺眼） |
| `textSecondary` | `#B3A5AC` | 温润灰玫副文字（WCAG AA/AAA 易读） |
| `textTertiary` | `#7A6C73` | 辅助刻标、时间戳、轻量提示 |
| `statusSuccess` | `#4ADE80` | 清透薄荷玉绿——充电中、电量健康、专注完成 |
| `statusWarning` | `#FBBF24` | 暖桃金——中高负载、低电量提醒 |
| `statusCritical` | `#FB7185` | 珊瑚玫红——极低电量、危险移除操作 |
| `statusInfo` | `#FF94BE` | 樱花柔粉——常规系统状态通知（保持亮屏、截屏完成等） |

---

## 3. 1.0 新增商业级组件视觉规范 (`IslandControlTokens`)

### 3.1 系统快捷控制条 (Quick-Control Bar — `SystemTabView` 底部)
- 容器高度 **`34 pt`**，连续圆角 `IslandRadius.controlBar (12 pt)`，采用 `.islandControlBarSurface()` 暖曜石毛玻璃容器。
- **音量滑块 + 一键静音**：
  - 轨道高度 **`5 pt`**（未填充 `obsidianControlTrack`，已填充使用 `volumeFillGradient`：`#B8326A → #FF5E99 → #FF94BE`）。
  - 拖拽滑块圆钮直径 **`13 pt`**，珍珠白主体 + 极淡玫瑰投影；静音态轨道切换为 `volumeMutedTrack`。
- **保持亮屏（防休眠）开关胶囊**：使用 `.islandQuickTogglePill(isActive:)` —— 关闭态为克制暗玻璃，开启态呈现 `keepAwakeActiveFill` (`#FF5E99 @ 18%`) + `keepAwakeActiveBorder` (`#FF94BE @ 42%`) + 克制玫瑰微光。
- **区域截屏按钮**：采用同规格暗玻璃胶囊，点击自动收起灵动岛并唤起系统区域截屏。

### 3.2 顶栏右翼实时微状态胶囊 (`ExpandedIslandView` 右翼)
- 高度 **`24 pt`**，水平内边距 `9 pt`，使用 `.islandStatusPillSurface(isEmphasized:)`。
- **常亮激活态**（如 `☕ 常亮中`）：强调态微玫瑰底色与香槟淡粉高光描边；
- **常规态**（实时电量 `⚡ 88%` 或时钟 `21:34`）：克制暗玻璃胶囊配等宽数字，与图钉（`26pt`）、收起按钮（`26pt`）在 `167.5pt` 右翼内均衡对称。

### 3.3 文件暂存卡片操作按钮 (`ShelfTabView`)
- 按钮尺寸 **`24 × 24 pt`**，连续圆角 `IslandRadius.actionButton (7 pt)`，使用 `.islandFileActionButtonSurface(isHovered:isDestructive:)`。
- 默认低噪暗玻璃底，悬停呈现柔和玫瑰光（`#FF5E99 @ 18%`），删除按钮悬停切换柔和珊瑚红（`#FB7185 @ 20%`），配合 `11pt` 精致 SF Symbol（复制 / 访达显示 / 移除）。

---

## 4. 动态刘海尺寸矩阵 (`IslandLayout.dimensions(for:notch:)`)

### 4.1 MacBook Air M5 实测基准 (`185.0 × 33.5 pt`, `cameraSafeWidth = 205.0 pt`)

| 状态 (`IslandPresentationStyle`) | 总宽 × 高度 | 单翼宽 `wingWidth` | `topSafeInset` | 底圆角 / 凹耳 | 零遮挡布局说明 |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **Collapsed Idle** *(静默休眠)* | `205 × 33.5 pt` | `0 pt` | `0 pt` | `10.5 / 10 pt` | 纯黑 `#000000` 严丝合缝贴合物理刘海 |
| **Collapsed Active** *(播放/计时)* | **`334 × 33.5 pt`** | `54.5 pt` | `0 pt` | `10.5 / 10 pt` | 与物理刘海底沿 100% 齐平；左翼封面、右翼波形/玫瑰倒计时 |
| **Peek** *(悬停轻预览)* | **`416 × 104 pt`** | `91.5 pt` | `33.5 pt` | `24 / 14 pt` | 内容区完整位于物理刘海下方 `y = 38..92 pt` |
| **Expanded** *(展开全功能舱)* | **`604 × 266 pt`** | `181.5 pt` | `33.5 pt` | `34 / 18 pt` | 左翼 4 个自适应中文 Tab + 中央 `205pt` 纯黑摄像头禁区 + 右翼状态胶囊/图钉/收起；正文 `y = 42..248 pt` |
| **TransientHUD** *(收起态通知)* | **`360 × 90 pt`** | `63.5 pt` | `33.5 pt` | `22 / 14 pt` | 中文瞬态提示位于刘海正下方 `y = 38..80 pt` |
| **DragHover** *(拖入文件迎宾)* | **`388 × 102 pt`** | `77.5 pt` | `33.5 pt` | `26 / 14 pt` | 磁吸拖放引导区位于刘海正下方 `y = 38..90 pt` |

### 4.2 无刘海屏优雅降级 (`hasNotch == false`)
- `collapsedIdle`: `156 × 32 pt` · `collapsedActive`: `248 × 36 pt` · `peek`: `376 × 62 pt` · `expanded`: `520 × 228 pt` · `transientHUD`: `332 × 54 pt` · `dragHover`: `368 × 72 pt`（`topSafeInset = 0`）。
- **悬浮窗画布参考尺寸 (`panelCanvasSize`)**：`680 × 372 pt`（充足容纳 `604 × 266 pt` 展开态 + 底部浮动 HUD + 柔和阴影与弹簧过冲）。

---

## 5. 排版层级 (`IslandTypography`) & 几何图形 (`NotchShape.swift`)

- **排版**：`displayTimer (30pt Rounded Semibold)`、`heroTitle (15pt Semibold)`、`sectionTitle (13pt Semibold)`、`body (12pt Medium)`、`caption (11pt Medium)`、`micro (10pt Medium)`、`monoValue (12pt Mono Semibold)`、`monoMicro (10pt Mono Medium)`。
- **几何图形**：
  - `NotchIslandShape`：顶部连续曲率反向凹耳 + 底部 Apple 连续超椭圆，支持 `AnimatablePair` 120fps 液态形变。
  - `NotchIslandRimShape`：开放式 U 型外轮廓（跳过顶边 `y = 0`），结合顶部透明渐变实现零接缝微光。
  - `HardwareNotchSilhouetteShape`：1:1 MacBook 硬件刘海轮廓，专供 QA 验收叠加真实摄像头模拟层。
  - `SquircleCardShape` & `CapsulePillShape`：内部卡片、控制条、操作按钮通用连续曲率 `InsettableShape`。
