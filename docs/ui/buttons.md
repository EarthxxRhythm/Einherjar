# 按钮（Buttons）

> **层级**：L2 展开
> **最后核对**：2026-12-05
> **上位文档**：`docs\process\engineering-constraints.md`（L1，冲突以 L1 为准）
> **状态**：现行
> **路径基准**：表中路径均相对仓库根
> **适用端**：双端

本文是按钮的**对外版规格**（裁定源），2026-12-05 用户拍板：全仓按钮从「厚底 3D」
改为**平面按压**。设计侧副本在 `design\04_component_specs\buttons.md`（不入库），
两份不一致时以本文为准。

> **2026-12-26 设计系统 v2 覆盖**：次操作按钮去描边（常态面 10% 白、按下 16% 白、
> 禁用 4% 白），§2 表中「描边 22% 白」一条作废，以 `docs/ui/design-system-v2.md` §2
> 为准；其余三变体语义、尺寸与验收口径不变。

实现真源：

| 端 | 共享组件 | 按压语义 |
|---|---|---|
| 鸿蒙 | `apps\harmony\entry\src\main\ets\components\AppButton.ets` | `apps\harmony\entry\src\main\ets\common\styles\ButtonPress.ets` |
| 安卓 | `apps\android\app\src\main\java\com\fittracker\app\ui\components\FtButton.kt` | `FtButton.kt` 内联（与鸿蒙同值） |

自动拦截：`apps\harmony\tools\check-code-rules.mjs` 的 **PB-01**。

## 1. 变更摘要

| | 旧（厚底 3D） | 新（平面按压） |
|---|---|---|
| 主操作常态 | #50ECA7 面 + 底部 4vp #45C9A1 厚边 | #50ECA7 面，无底边 |
| 主操作按下 | 厚边收平至 0 + 整体下沉 2vp | 面 #45C9A1 + `scale(.99)` |
| 次操作按下 | `scale(.985)` | 面 6% 白 → 10% 白，不缩放 |
| 文字按钮按下 | `scale(.985)` | 字色 62% 白 → 92% 白，不缩放 |
| 令牌 | `PRESS_DEPTH` / `PRESS_SHIFT`（已删除） | `PRESS_CTA_SCALE = 0.99` |
| 时长 | 120ms | 120ms（不变） |

**为什么废弃**：厚底要在每个手写 CTA 里各写一份 `.border({ width: { bottom } })` +
`.translate()`（改版前全仓 15 处副本），漏改一处就会同屏出现两种按钮语汇；且 4vp 硬边
在 40 高的小按钮上会挤压文字行高，并逼迫内容写 `padding(bottom = depth)` 避让。
平面色阶 + 1% 内收在小尺寸下同样可读，且只有一处实现。

## 2. 三变体 × 四态

色值为**两端同值**。鸿蒙 token 见 `ColorTokens.*`，安卓见 `FtColor.*`。

### 主操作（Primary）

| 状态 | 面 | 字 | 缩放 | 备注 |
|---|---|---|---|---|
| 常态 | `#50ECA7`（`PRIMARY` / `FtColor.accent`） | `#07100B`（`BUTTON_ON_PRIMARY` / `FtColor.onAccent`） | 1 | 禁用/加载时不产生可按错觉 |
| 按下 | `#45C9A1`（`PRIMARY_PRESSED` / `FtColor.accentDeep`） | 不变 | `.99` | 120ms，`EASE_MOTION` |
| 禁用 | 鸿蒙 `SURFACE_DISABLED` / 安卓面不变、字 `white32` | 鸿蒙 `TEXT_DISABLED` | 1 | 无按压反馈 |
| 获焦 | 面不变 | 字不变 | 1 | 外圈 2vp `BUTTON_FOCUS_RING`（accent 30%） |

### 次操作（Secondary）

2026-12-05 设计侧二次校准（实测 3% 面在弹窗面 1.07:1、卡片面 1.35:1，两种面上都接近不可见）：

| 状态 | 面 | 描边 | 字 | 缩放 |
|---|---|---|---|---|
| 常态 | 6% 白 `rgba(255,255,255,0.06)`（`BUTTON_SECONDARY_BG` / `FtColor.buttonSecondary`） | 1px 22% 白（`BUTTON_SECONDARY_BORDER` / `buttonSecondaryBorder`） | `#F7FBF8`（`BUTTON_SECONDARY_LABEL` / `FtColor.txtHi`） | 1 |
| 按下 | 10% 白 `rgba(255,255,255,0.10)`（`BUTTON_SECONDARY_BG_PRESSED`） | 不变 | 不变 | 1（只变色阶） |
| 禁用 | 2% 白 `rgba(255,255,255,0.02)` | 8% 白 `rgba(255,255,255,0.08)` | 32% 白 `rgba(255,255,255,0.32)` | 1 |
| 获焦 | 面不变 | 换 accent 60% `rgba(80,236,167,0.60)` | 不变 | 1 + 外圈 2vp accent 30% `rgba(80,236,167,0.30)` |

描边对比度 2.01（弹窗面）/ 2.28（卡片面）：**不追 3:1 是刻意的**——那要 ≈34% 描边，
深色界面上会变成视觉噪音；可访问性由文字承担（13:1）。

### 文字（Text / Ghost）

| 状态 | 面 | 字 | 缩放 |
|---|---|---|---|
| 常态 | 透明 | 62% 白 `rgba(255,255,255,0.62)`（`BUTTON_TEXT` / `FtColor.white62`） | 1 |
| 按下 | 透明 | 92% 白 `rgba(255,255,255,0.92)`（`BUTTON_TEXT_PRESSED` / `FtColor.white92`） | 1 |
| 禁用 | 透明 | 32% 白 `rgba(255,255,255,0.32)` | 1 |
| 获焦 | 透明 | 不变 | 1 + 外圈 2vp accent 30% |

> 获焦态已在两端实现：`FtButton` / `AppButton` 与手写 CTA 都在 `onFocus` 时画外圈，
> 次操作同时把 1px 描边换成 accent 60%。触屏不触发，键盘 / TV / 外接指针可见；
> 页面里不要另发明一套焦点视觉。

## 3. 尺寸与排版

| 项 | 基准值 | 说明 |
|---|---|---|
| 卡片内 CTA 高 | 40 | 如首页今日卡、首练卡；`minHeight` 实现，字号放大（≤1.3×）可长高 |
| 卡片内 CTA 圆角 | 20 | 胶囊 |
| 页面级全宽 CTA 高 | 50–52 | 沿用各页原型既有值，**本次不改** |
| 页面级全宽 CTA 圆角 | 16–26 | 沿用各页原型既有值，**本次不改** |
| 字号 / 字重 | 13.6–16 / 600–700 | **本次一律不改**，只换反馈形态 |
| 水平内边距 | 组件默认 token | 全宽 CTA 用 `padding(0)` 由外层控制 |

原则：**只换反馈形态，不改布局、高度、字号、配色**。新页面优先用 `AppButton` / `FtButton`；
确实要手写（固定设计空间宽度、自定义字体/阴影、长按语义、`layoutWeight` 分栏）时，
按压语义必须引用 `ButtonPress`（鸿蒙）或与 `FtButton` 同值（安卓），不得复制厚度写法。

## 4. 反模式（PB-01 会拦）

```ts
// ❌ 厚度令牌（`DuTokens.PRESS_DEPTH` 已随按钮改版删除，此处只作反例，勿抄）
.border({ width: { bottom: this.pressed ? 0 : DuTokens.PRESS_DEPTH }, color: { bottom: ACCENT_DEEP } })
// ❌ 硬编码底边厚度
.border({ width: { bottom: 4 }, color: { bottom: ACCENT_DEEP } })
// ❌ 为厚底让位
.padding(bottom = depth)
// ❌ 位移模拟下沉
.translate({ y: this.pressed ? 2 : 0 })
```

```ts
// ✅ 平面按压
.backgroundColor(ButtonPress.face(ButtonVariant.Primary, this.pressed))
.scale({ x: ButtonPress.scale(ButtonVariant.Primary, this.pressed), y: ButtonPress.scale(ButtonVariant.Primary, this.pressed) })
.animation({ duration: ButtonPress.DURATION, curve: ButtonPress.EASE })
```

## 5. 手写 CTA 的收口边界

能收进共享组件的已收；以下保留手写，原因逐条列明：

| 位置 | 保留原因 |
|---|---|
| `features\pencil\pages\PencilWelcomePage.ets` | 固定 382×52 设计空间坐标 + 自定义阴影，`AppButton` 无固定宽/自定义阴影入参 |
| `features\pencil\pages\PencilLoginPage.ets` / `PencilRegisterPage.ets` | 自定义阴影与 `margin(top)`，且包在认证布局的滚动容器里 |
| `features\pencil\pages\PencilPreviewPage.ets` | 圆角 26 与自定义阴影来自原型 `.pv-btn-primary` |
| `features\workout\pages\WorkoutCompletePage.ets` | 底部 dock 内固定 52 高、全宽 |
| `features\pencil\components\ActiveContent.ets` | 长按累计进度（hold）与 `enabled` 联动，手势不是单纯 click |
| `features\pencil\components\active\ActiveSetRecorder.ets` | 弹窗内 50 高、`margin(top)` |
| `features\pencil\components\WeightRecordDialog.ets` | `saving` 与按下同态、`layoutWeight` 分栏 |
| `features\pencil\components\PlanGroupDetailContent.ets` | `isCurrent` / `enabling` 双禁用条件与图标行布局 |
| `features\pencil\components\HomeContent.ets` | 卡片内 40 高、自定义中文字体族 |
| `features\pencil\components\ProfileEditContent.ets` | 保存中态与页面滚动容器绑定 |

以上全部已改为引用 `ButtonPress`（或与 `FtButton` 同值），**没有第二份厚度实现**。

## 6. 设备验收（改完按压那批之后逐条核）

这四条都能在真机/模拟器上一眼判定，**不需要读代码**。前三条来自「厚底 → 平面」这次改版的差异面，第四条是这类改版最容易漏的：

| # | 判据 | 反例（就是本次要消掉的样子） |
| --- | --- | --- |
| 1 | 三变体（主 / 次 / 文字）按下时**位置不动**，只有面或字色变化 | `translate({ y: 2 })`、厚边收平导致的整体下沉 |
| 2 | 任何 CTA 底部**没有 4vp 实心深色边**，也没有为它让位的 `padding(bottom)` | 卡片底部多出一圈更深的面 |
| 3 | 主操作按下 `#50ECA7 → #45C9A1` + `scale .99`、120ms | 按下仍是 `#50ECA7`（说明 `ButtonPress.face` 没接上） |
| 4 | 禁用态**不产生可按错觉**：不下沉、不变色、无缩放 | 按住禁用按钮仍有反馈 |

**第 3 条的硬核法**：抓一帧「按下中」，取按钮实心区像素，应为 `(69, 201, 161)` = `#45C9A1`。比"看着变深了"可靠，也能区分"改了面"和"只改了文字色"。

**一条边界**：`ButtonPress` 是三变体 × 四态的唯一真源，但**不含布局**（高度、宽度、圆角仍在 `DesignTokens.BUTTON_HEIGHT_*` 与各页手写）。改版之后若看到按钮**高度变了**，那不是这套按压带来的，是别的改动混进来了——**先停下确认，不要顺手调**。
