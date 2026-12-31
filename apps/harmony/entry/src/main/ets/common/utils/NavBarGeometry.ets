/**
 * NavBarGeometry —— 底部导航（胶囊轨道 + 右侧训练键）的几何与手势纯函数层。
 *
 * ── 为什么单独成文件 ───────────────────────────────────────────
 * F1 底栏要同时满足四件事：①两端（ArkUI / Compose）几何逐值一致；②390dp 参考屏与 F1
 * 规格吻合；③窄屏 320dp 压格子不裁切；④拖动/甩动/形变的行为可断言。前三条都不该藏在组件的
 * build 里——组件只管「把值画出来」。Android 侧 `FtNavGeometry.kt` 是逐行同构实现，
 * `tools/check-nav-parity.test.mjs` 直接比对两份源码里的常量字面量与布局规则。
 *
 * ── F1 的来源（Cindy 规格，2026-12-22 用户批准实施）────────────
 * DJI 式悬浮毛玻璃胶囊：格 62×48、轨道 262×60、图标 22、训练键 60、间距 10。
 * 关键自洽：`262 + 10 + 60 = 332`；390 参考宽整组居中，两侧各 29。
 * 注：F1 渲染图里胶囊是 flex 撑满左右 16，格子靠 space-around 分布；本实现保留既有
 * 「整组居中 + 窄屏压格子」求解器，故 390 时两侧为 29 而非 16（格宽/轨道/键径按 F1）。
 * 此前的 2026-12-10 紧凑口径（格 52 / 轨道 218 / 键 63）与 v3/Mimo 口径均不再使用。
 *
 * ── 坐标约定 ─────────────────────────────────────────────────
 * 「内容坐标」= 轨道内部、已扣掉 BORDER + CAPSULE_PAD 的坐标（0 = 第一格左边缘）。
 * 「槽位坐标」= 以「格」为单位的浮点位置：0 = 第 1 格中心，3 = 第 4 格中心。
 * 槽位坐标与格宽无关，所以 320 压格子时位移/甩动/橡皮筋的逻辑一行都不用改。
 *
 * 「轨道坐标」= 以轨道左边缘为原点（含描边与内边距）。`indicatorOffsetX()` 返回这个，
 * Compose 可直接用；ArkUI 的子组件布局原点已经是内容区原点，调用时要减 `BORDER + PAD`。
 */

/**
 * 参考几何常量（390dp 屏，F1 规格）。两端必须逐值相同。
 *
 * 注意 `SLOT_WIDTH` 是**参考值**：320dp 窄屏会压到 51（见 `resolveNavLayout`），
 * 所以任何用到格宽的公式都必须从 `NavLayout.slotWidth` 取，不要直接读这个常量。
 */
export class NavMetrics {
  /** 轨道描边宽：2026-12-26 真机反馈去描边、柔阴影（覆盖 F1 1px 描边），恒为 0。原描边占的 1vp 并入内边距，外尺寸不变。 */
  static readonly BORDER: number = 0

  /** 胶囊左右内边距：F1 为 6，去描边后并入原描边 1 → 7（内容区原点与轨道宽不变）。 */
  static readonly CAPSULE_PAD: number = 7

  /** 胶囊上下内边距：(60 − 48) / 2 = 6（去描边后），使内容高恰为 48。 */
  static readonly CAPSULE_PAD_VERTICAL: number = 6

  /**
   * 参考格宽 = 节距（F1：单 Tab 62×48）。轨道 262，组 332，390 时两侧各 29。
   * 320 窄屏压到 51（见 resolveNavLayout），仍 ≥ 44 触控下限。
   */
  static readonly SLOT_WIDTH: number = 62

  /** 轨道高（F1：60，与训练圆钮同高、底部对齐）。 */
  static readonly TRACK_HEIGHT: number = 60

  /** 选中滑块：48 正圆（F1 单 Tab 高 48 / 圆角 24），在 62 格内居中。 */
  static readonly INDICATOR_SIZE: number = 48

  /** Tab 图标边长（F1：22）。 */
  static readonly TAB_ICON_SIZE: number = 22

  /** 训练圆钮图标边长（2026-12-26 用户要求 26→32，覆盖 F1 26；圆钮 60 不变，每边留白 14）。 */
  static readonly WORKOUT_ICON_SIZE: number = 32

  /** 底栏距屏幕底（F1：22，外加系统手势条安全区由壳层处理）。 */
  static readonly BOTTOM_INSET: number = 22

  /** 训练圆钮直径（F1：60×60，与胶囊同高）。 */
  static readonly WORKOUT_SIZE: number = 60

  /** 轨道与训练键的间距（F1：**固定 10**，不弹性拉伸）。 */
  static readonly MIN_GAP: number = 10

  /** 组（轨道+间距+训练键）贴屏幕左右的最小留白。 */
  static readonly SIDE_PADDING: number = 16

  /** 组不再变宽的最宽手机（Mimo 440dp）。超宽屏组居中、两侧留白继续变大。 */
  static readonly MAX_VIEWPORT: number = 440

  /** 导航目的地数（训练键不算 Tab）。 */
  static readonly TAB_COUNT: number = 4

  /** 窄屏压格子的触控下限（再压就不能点了）。 */
  static readonly MIN_SLOT_WIDTH: number = 44

  /** 按下时轨道鼓起比例（FlClash press 弹簧的行程，与几何无关）。 */
  static readonly TRACK_PRESS_SCALE: number = 1.03

  /** 按下时滑块放大比例（lift 弹簧的行程）。 */
  static readonly INDICATOR_LIFT_SCALE: number = 1.06

  /** 越界橡皮筋上限（vp）：滑块最多被拖出轨道边缘这么远。 */
  static readonly MAX_OVERSHOOT: number = 24

  /** 橡皮筋软度：FlClash 的 0.55，越大越「拉不动」。 */
  static readonly RUBBER_SOFTNESS: number = 0.55

  /** 起拖判定距离（vp）。低于它仍按「轻点」处理。 */
  static readonly DRAG_SLOP: number = 6

  /** 甩动投影时长（秒）。 */
  static readonly THROW_PROJECTION_SECONDS: number = 0.1

  /** jelly 形变夹取区间（FlClash `_wobble` 同值）。 */
  static readonly JELLY_MAX: number = 0.20
  static readonly JELLY_MIN: number = -0.15

  /** 刹车项权重（0.15）：与上限 0.20 分开写，公式才读得出来是两个软饱和项相加。 */
  static readonly JELLY_BRAKING: number = 0.15


  /** 滑块位置静止容差（槽位单位）：小于它视作「已到位」。 */
  static readonly SETTLE_EPSILON: number = 0.01

  /** 抬起后高亮回落的下限窗口（ms）= 跨一格的到位时间。窗口 = clamp(BASE × 跨格数, BASE, MAX)。 */
  static readonly HIGHLIGHT_HOLD_BASE: number = 220

  /** 高亮回落窗口上限（ms）：跨 2 格及以上封顶，否则高亮会「赖」在放大态。 */
  static readonly HIGHLIGHT_HOLD_MAX: number = 400

  /**
   * 参考轨道宽 = 62×4 + 6×2 + 1×2 = 262（**不含**间距与训练键）。
   * 由 `resolveNavLayout` 按屏宽重算；这条常量只在参考屏下成立。
   */
  static readonly TRACK_WIDTH: number = 262
}

/**
 * 一次布局求解的结果。所有长度单位与调用方一致（ArkUI 为 vp，Compose 为 dp）。
 *
 * 为什么要按屏宽求：v3 的两条规则都依赖可用宽度——①≥376dp 时组居中、两侧留白随屏宽变；
 * ②<376dp 时压格子保不裁切。把结果对象传下去，组件只读不算。
 */
export class NavLayout {
  /** 实际格宽（节距）。320dp 时为 51，390dp 及以上为 62。 */
  slotWidth: number = NavMetrics.SLOT_WIDTH
  /** 轨道宽 = slotWidth×4 + 内边距 + 描边。 */
  trackWidth: number = NavMetrics.TRACK_WIDTH
  /** 轨道高，恒定 60。 */
  trackHeight: number = NavMetrics.TRACK_HEIGHT
  /** 滑块直径，恒定 48。 */
  indicatorSize: number = NavMetrics.INDICATOR_SIZE
  /** Tab 图标边长，恒定 22。 */
  iconSize: number = NavMetrics.TAB_ICON_SIZE
  /** 训练圆钮直径，恒定 60。 */
  workoutSize: number = NavMetrics.WORKOUT_SIZE
  /** 轨道与训练键的间距，恒定 10。 */
  gap: number = NavMetrics.MIN_GAP
  /** 组左侧（=右侧）的屏幕留白。 */
  sideInset: number = NavMetrics.SIDE_PADDING

  /** 轨道内容宽（扣描边与内边距）：恰好 = slotWidth × 4。 */
  contentWidth(): number {
    return this.trackWidth - NavMetrics.BORDER * 2 - NavMetrics.CAPSULE_PAD * 2
  }

  /** 轨道内容高（扣描边与竖向内边距）：60 − 2 − 10 = 48，恰为单 Tab 高。 */
  contentHeight(): number {
    return this.trackHeight - NavMetrics.BORDER * 2 - NavMetrics.CAPSULE_PAD_VERTICAL * 2
  }

  /** 组总宽 = 轨道 + 间距 + 训练键（参考屏为 332）。 */
  groupWidth(): number {
    return this.trackWidth + this.gap + this.workoutSize
  }
}

/**
 * 按可用宽度求解布局（两端同式，F1 数值）。
 *
 * ```
 * W'      = min(W, 440)                       // 超宽屏组不再变宽
 * group   = 262 + 10 + 60 = 332               // 参考组宽
 * 若 W' − 2×16 ≥ group：  slot = 62，sideInset = max(16, (W' − group) / 2)
 * 否则（窄屏）：          slot = (W − 32 − 10 − 60 − 12 − 2) / 4，sideInset = 16
 * ```
 *
 * 320dp：slot 51、轨道 218、组 288、两侧 16（恰好占满，不裁切；51 ≥ 44）。
 * 390dp：slot 62、轨道 262、组 332、两侧 29（整组居中）。
 */
export function resolveNavLayout(availableWidth: number): NavLayout {
  const layout: NavLayout = new NavLayout()
  const viewport: number = Math.min(availableWidth, NavMetrics.MAX_VIEWPORT)
  const referenceTrack: number =
    NavMetrics.SLOT_WIDTH * NavMetrics.TAB_COUNT + NavMetrics.CAPSULE_PAD * 2 + NavMetrics.BORDER * 2
  const referenceGroup: number = referenceTrack + NavMetrics.MIN_GAP + NavMetrics.WORKOUT_SIZE

  if (viewport - NavMetrics.SIDE_PADDING * 2 >= referenceGroup) {
    layout.slotWidth = NavMetrics.SLOT_WIDTH
    const centered: number = (viewport - referenceGroup) / 2
    layout.sideInset = centered > NavMetrics.SIDE_PADDING ? centered : NavMetrics.SIDE_PADDING
  } else {
    const usable: number = availableWidth - NavMetrics.SIDE_PADDING * 2 -
      NavMetrics.MIN_GAP - NavMetrics.WORKOUT_SIZE -
      NavMetrics.CAPSULE_PAD * 2 - NavMetrics.BORDER * 2
    const compressed: number = usable / NavMetrics.TAB_COUNT
    layout.slotWidth = compressed > NavMetrics.MIN_SLOT_WIDTH ? compressed : NavMetrics.MIN_SLOT_WIDTH
    layout.sideInset = NavMetrics.SIDE_PADDING
  }
  layout.trackWidth = layout.slotWidth * NavMetrics.TAB_COUNT +
    NavMetrics.CAPSULE_PAD * 2 + NavMetrics.BORDER * 2
  return layout
}

/**
 * 软饱和：`sat(x) = 1 − 2/(e^{2x} + 1)`，x ≤ 0 时为负——呼出前先归零，
 * 避免「反向速度」被算成拉伸。与 FlClash 的 `saturate` 同式。
 */
export function saturate(x: number): number {
  return 1 - 2 / (Math.exp(2 * x) + 1)
}

/**
 * 越界橡皮筋：把「手指越过边界的距离」压成「滑块能走的距离」。
 *
 * `1 − 1/(|o|·0.55/24 + 1)` 的值域是 [0, 1)，乘回 24 后**永不越界**。
 *
 * @param overshoot 手指越界距离（vp，带符号：负 = 越过左边界）
 */
export function rubberBand(overshoot: number): number {
  const magnitude: number = Math.abs(overshoot)
  if (magnitude === 0) {
    return 0
  }
  const limit: number = NavMetrics.MAX_OVERSHOOT
  const squeezed: number = limit * (1 - 1 / (magnitude * NavMetrics.RUBBER_SOFTNESS / limit + 1))
  return overshoot < 0 ? -squeezed : squeezed
}

/**
 * 形变量：`s = 0.2·sat(|v|/3) − 0.15·sat(braking/25)`，v 单位「格/秒」，夹在 [−0.15, 0.20]。
 *
 * 形变只作用于**横向**（`scaleX`），竖向恒为 `lift`；观感旋钮只剩 `JELLY_MAX` 与软饱和尺度。
 */
export function jellyStretch(velocityInSlots: number, brakingInSlots: number): number {
  const stretch: number =
    NavMetrics.JELLY_MAX * saturate(Math.abs(velocityInSlots) / 3) -
      NavMetrics.JELLY_BRAKING * saturate(brakingInSlots / 25)
  if (stretch > NavMetrics.JELLY_MAX) {
    return NavMetrics.JELLY_MAX
  }
  if (stretch < NavMetrics.JELLY_MIN) {
    return NavMetrics.JELLY_MIN
  }
  return stretch
}

/**
 * 横向形变上限：滑块（含 lift 放大后）不得超出格宽。
 *
 * 390vp：`62 / (48 × 1.06) − 1 = 0.218` > `JELLY_MAX`，上限不生效（形变夹在 0.20）；
 * 320vp：`51 / (48 × 1.06) − 1 = 0.002`，拉伸几乎被压平（窄屏不能顶到相邻格）。
 */
export function maxStretch(lift: number, indicatorSize: number, slotWidth: number): number {
  if (lift <= 0 || indicatorSize <= 0) {
    return 0
  }
  const allowed: number = slotWidth / (indicatorSize * lift) - 1
  return allowed > 0 ? allowed : 0
}

/** 内容坐标 → 槽位坐标（浮点）。第 i 格中心正好是 i。与格宽有关，故显式传入。 */
export function slotPositionAt(contentX: number, slotWidth: number): number {
  return (contentX - slotWidth / 2) / slotWidth
}

/**
 * 内容坐标 → 命中的格下标。
 *
 * 按**格子**而不是最近中心判定：点在两个图标中间偏左就选左边那格，容错更符合拇指直觉。
 */
export function slotIndexOf(contentX: number, slotWidth: number): number {
  const raw: number = Math.floor(contentX / slotWidth)
  if (raw < 0) {
    return 0
  }
  if (raw > NavMetrics.TAB_COUNT - 1) {
    return NavMetrics.TAB_COUNT - 1
  }
  return raw
}

/**
 * 槽位坐标 → 滑块在轨道内的横向偏移（滑块在格内居中）。返回**轨道坐标**。
 *
 * ArkUI 的子组件布局原点已经是内容区原点（父尺寸 − border − padding），
 * 所以鸿蒙侧调用时要减 `BORDER + CAPSULE_PAD`；Compose 可直接用。
 */
export function indicatorOffsetX(position: number, slotWidth: number): number {
  return NavMetrics.BORDER + NavMetrics.CAPSULE_PAD + position * slotWidth +
    (slotWidth - NavMetrics.INDICATOR_SIZE) / 2
}

/**
 * 滑块位置（槽位坐标）→ **应该染成主色的那一格**。
 *
 * 「选中态只由滑块表达」（F1：滑块下图标纯白、其余 62% 白）：颜色跟滑块中心落在
 * 哪一格，不跟 `currentKey`——后者会在拖动中读出两个选中。越界时夹回两端。
 */
export function litTabIndex(position: number): number {
  const rounded: number = Math.round(position)
  if (rounded < 0) {
    return 0
  }
  if (rounded > NavMetrics.TAB_COUNT - 1) {
    return NavMetrics.TAB_COUNT - 1
  }
  return rounded
}

/**
 * 抬起后高亮回落的等待窗口（ms）：`clamp(220 × |跨格数|, 220, 400)`。
 *
 * ArkUI 的 `animateTo` 可用 `onFinish` 给到位信号，但连点会打断动画、onFinish 可能不回调；
 * 所以 onFinish 之外再挂这个按距离缩放的看门狗。
 */
export function highlightHoldMs(slotDelta: number): number {
  const raw: number = NavMetrics.HIGHLIGHT_HOLD_BASE * Math.abs(slotDelta)
  if (raw < NavMetrics.HIGHLIGHT_HOLD_BASE) {
    return NavMetrics.HIGHLIGHT_HOLD_BASE
  }
  if (raw > NavMetrics.HIGHLIGHT_HOLD_MAX) {
    return NavMetrics.HIGHLIGHT_HOLD_MAX
  }
  return raw
}

/** 越界夹取：越出 [0, TAB_COUNT−1] 的部分套橡皮筋。 */
export function clampWithRubberBand(rawPosition: number, slotWidth: number): number {
  const last: number = NavMetrics.TAB_COUNT - 1
  if (rawPosition < 0) {
    return rubberBand(rawPosition * slotWidth) / slotWidth
  }
  if (rawPosition > last) {
    return last + rubberBand((rawPosition - last) * slotWidth) / slotWidth
  }
  return rawPosition
}

/**
 * 甩动投影：松手速度按 100ms 投影换「还能多跨几格」，最多跨一格，
 * 且结果夹在「手指所在格 ±1」内。
 */
export function projectThrow(fingerPosition: number, velocityInSlots: number): number {
  const last: number = NavMetrics.TAB_COUNT - 1
  let base: number = Math.round(fingerPosition)
  if (base < 0) {
    base = 0
  }
  if (base > last) {
    base = last
  }
  let target: number = fingerPosition + velocityInSlots * NavMetrics.THROW_PROJECTION_SECONDS
  if (target - base > 1) {
    target = base + 1
  }
  if (base - target > 1) {
    target = base - 1
  }
  let index: number = Math.round(target)
  if (index < 0) {
    index = 0
  }
  if (index > last) {
    index = last
  }
  return index
}

/**
 * 底部 dock（胶囊浮层）给**可滚动内容**让出的高度。
 *
 * 底栏是浮层、内容穿到屏幕底；各内容组件在列表末尾补这段留白，
 * 保证最后一张卡片能滚到胶囊上方（注意：留白要**随内容滚动**，不是把整页上推）。
 *
 * F1：= 距底 22 + 胶囊高 60 + 14 呼吸 = 96（与格宽无关，窄屏同样 96）。
 */
export const DOCK_INSET: number = NavMetrics.BOTTOM_INSET + NavMetrics.WORKOUT_SIZE + 14

/** 参考屏（390dp）下的整行占宽：组 332 + 两侧各 29 = 390。 */
export function referenceRowWidth(): number {
  const layout: NavLayout = resolveNavLayout(390)
  return layout.groupWidth() + layout.sideInset * 2
}

/** 窄屏（320dp）下是否放得下（不裁切的判据）。 */
export function fitsNarrowestViewport(): boolean {
  const layout: NavLayout = resolveNavLayout(320)
  return layout.groupWidth() + layout.sideInset * 2 <= 320
}
