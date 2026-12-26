# AuraIsland — 多主题旗舰视觉与交互设计规范

> **品牌视觉定位**：**Hardware-Fused Liquid Obsidian × 6 Curated Industrial Themes**
> 面向 MacBook 刘海屏（以实测 **MacBook Air M5 `Mac17,4`**：`1710 × 1107 pt @2x`、物理刘海 **`185.0 × 33.5 pt`**、菜单栏 `34.0 pt` 为基准）打造的商业级 macOS 灵动岛应用。支持 6 套材质、光影、几何与仪表风格全链路联动的主题，并优雅向下兼容外接/无刘海显示器。

---

## 1. 核心美学原则

1. **纯黑硬件物理融接 (`#000000` Seamless Bezel Fusion)**
   - 无论切换哪套主题，顶部刘海融合区（`0%–22%`）及收起态主体始终严格锁定纯黑 **`#000000` (`IslandColors.hardwareBlack`)**，与 MacBook 物理黑边框和摄像头槽 100% 同色无缝融合。
   - 展开态壳体在刘海下方过渡至各主题专属的黑曜石/哑光炭黑/深海蓝纵深渐变，并在底沿内侧叠加极克制的光学焦散回光（`bottomCausticColor`），赋予真实玻璃器皿般的立体质感。
2. **去套娃边框与呼吸感留白 (Zero Nested-Box Clutter)**
   - 展开态取消多余的内层大框（`deckShape`），改用极细光学水平分割线衔接顶部刘海栏与下方功能舱，让内容卡片直接呼吸于外壳之内。
   - 顶部 Tab 底轨、状态胶囊采用无框静默底色；暂存台/待办行内操作按钮常态隐去方框，仅在鼠标悬停时浮现柔和胶囊高亮。
3. **物理刘海零遮挡 (`cameraSafeWidth` Guarantee)**
   - 摄像头安全死区：`cameraSafeWidth = hasNotch ? notchWidth + 20 : 0`（MBA M5 为 **`205.0 pt`**）。
   - 收起态与横向等高通知条高度严格锁定 `notchHeight`（`33.5 pt`），零向下溢出遮挡应用窗口。
4. **全简体中文与等宽数字排版**
   - 所有倒计时、电量、CPU/MEM 读数、音量与音乐时间戳强制启用 `.monospacedDigit()`，避免数字跳动。
5. **封面与列表**
   - 待机时，海岸插画与封面共用主题色。日间为本地时间 06:00 到 18:00，夜间显示星空和灯塔。时间取自已有的系统采样，插画不使用逐帧动画。
   - 无刘海屏收起时中间可显示曲名。刘海屏始终保留摄像头安全区域。轻预览在有曲目时提供播放、暂停和切歌操作，无曲目时展示四个页面入口。
   - 电量提示的右侧显示百分比和按实际比例填充的电池图标，有充电耗时估计时一并显示。
   - 有真实专辑封面时保留原图。无封面时使用静态 SwiftUI Canvas 绘制山脊、月亮和水面。曲目种子固定构图，主题决定天空色彩。22 pt 的收起态省略星点与水面细节。
   - 待办和文件列表常态使用缩进的 0.5 pt 分隔线，悬停或选中时整行着色。普通待办的旗标预留固定空间，避免悬停时标题宽度变化。

---

## 2. 六套内置主题体系 (`IslandTheme`)

每套主题不仅定义色板，还联动壳体纵深渐变、卡片圆角缩放（`cardRadiusScale`）、环境光晕与极光权重（`auroraOpacityScale` / `haloOpacityScale`）、频谱柱形态（`usesSegmentedBars`）、底部焦散反光（`bottomCausticColor`）与精密仪表细节（`usesPrecisionDialDetails`）：

| Theme Case | 中文名 | 风格定位 | 主色 / 辅色 | 专属材质与细节 |
| :--- | :--- | :--- | :--- | :--- |
| `titaniumGlass` *(默认)* | **液态钛银** | Apple Pro / visionOS 极简 | `#E2E8F0` / `#93C5FD` | 纯净冷白银光学折边、极克制极光权重（`0.24`）、冷白焦散反光 |
| `braunHardware` | **博朗机械** | Dieter Rams / Teenage Engineering | `#FF5C1A` / `#FF9F43` | 哑光暖炭黑、`0.68×` 利落机械切角、硬朗柱状频谱、**16 刻度表盘 + 示波器网格** |
| `glacierAurora` | **冰川极光** | 北欧通透冷光玻璃 | `#38BDF8` / `#2DD4BF` | 深海极夜蓝底、高通透冰青玻璃卡片、冰蓝极光折边 |
| `kyotoMatcha` | **京都墨玉** | 东方墨韵 / 侘寂极简 | `#5EEAD4` / `#E6D5A9` | 黛墨松烟底色、温润和纸米白字色、青瓷玉绿与香槟金调和 |
| `cyberCobalt` | **午夜线性** | Linear / Raycast 极客暗黑 | `#818CF8` / `#38BDF8` | 深邃午夜靛黑、电光靛紫到冰蓝棱镜描边 |
| `midnightRose` | **丝绒玫瑰** | 高定黑曜暗夜柔粉 | `#F472B6` / `#F9A8D4` | 洁净深黑曜底色、香槟柔粉主按钮、克制暗莓环境晕影 |

---

## 3. 岛内实时主题切换与交互规范

- **顶栏右上翼主题圆球 (`themeSwatchButton`)**：24×24 双色宝石圆球，实时反映当前主题双色调。
  - **单击**：在展开态顶部平滑滑出胶囊式 **实时主题栏 (`liveThemeDockStrip`)**，不遮挡当前 Tab，可直接点击 6 套主题在音乐/待办/暂存/系统任意界面上实时预览换肤。
  - **`⌥ Option + 单击`**：快速轮换至下一套主题，并在顶栏右上翼以紧凑胶囊反馈主题名称。
- **菜单栏联动**：顶部菜单栏「外观主题风格」子菜单与 `UserDefaults` (`com.auraisland.selectedTheme`) 实时同步持久化。

---

## 4. 动态刘海尺寸矩阵 (`IslandLayout.dimensions(for:notch:)`)

### MacBook Air M5 实测基准 (`185.0 × 33.5 pt`, `cameraSafeWidth = 205.0 pt`)

| 状态 (`IslandPresentationStyle`) | 总宽 × 高度 | 单翼宽 `wingWidth` | `topSafeInset` | 底圆角 / 凹耳 |
| :--- | :---: | :---: | :---: | :---: |
| **Collapsed Idle** *(静默休眠)* | `205 × 33.5 pt` | `0 pt` | `0 pt` | `10.5 / 10 pt` |
| **Collapsed Active** *(播放/暂存)* | `334 × 33.5 pt` | `54.5 pt` | `0 pt` | `10.5 / 10 pt` |
| **Peek** *(悬停轻预览)* | `416 × 104 pt` | `91.5 pt` | `33.5 pt` | `24 / 14 pt` |
| **Expanded** *(展开全功能舱)* | `604 × 266 pt` | `181.5 pt` | `33.5 pt` | `32 / 18 pt` |
| **TransientHUD** *(横向等高通知)* | `508 × 33.5 pt` | `141.5 pt` | `0 pt` | `10.5 / 10 pt` |
| **DragHover** *(拖入文件双选)* | `476 × 130 pt` | `120.5 pt` | `33.5 pt` | `28 / 15 pt` |

- **无刘海屏优雅降级 (`hasNotch == false`)**：`collapsedIdle (156×32)` · `collapsedActive (248×36)` · `peek (376×62)` · `expanded (520×228)` · `transientHUD (332×54)` · `dragHover (444×102)`。
- **悬浮窗画布参考尺寸 (`panelCanvasSize`)**：`740 × 396 pt`。
