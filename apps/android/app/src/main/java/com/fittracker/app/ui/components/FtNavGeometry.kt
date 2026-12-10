package com.fittracker.app.ui.components

import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.roundToInt

/**
 * 底部导航（胶囊轨道 + 右侧训练键）的几何与手势纯函数层 —— Android 侧等同实现。
 *
 * 与鸿蒙 `common/utils/NavBarGeometry.ets` **逐值同构**：同一批常量、同一套布局求解、同一套
 * 坐标约定。两份源码的常量字面量由 `tools/check-nav-parity.test.mjs` 直接比对。
 *
 * v3（2026-12-05）：「位置、大小、间距按 DJI Mimo 来」——参考值 393dp（轨道 272×54、
 * 节距 65.5、滑块 48、图标 20、训练键 63、间距 9、组居中两留白 24.5）。窄屏压格子保不裁切。
 *
 * 坐标约定：
 * - **内容坐标**：轨道内部、已扣掉 [FtNavMetrics.BORDER] + [FtNavMetrics.CAPSULE_PAD]。
 * - **槽位坐标**：以「格」为单位的浮点位置（0 = 第 1 格中心，3 = 第 4 格中心）。与格宽无关，
 *   所以 320 压格子时位移/甩动/橡皮筋逻辑不用改。
 */
object FtNavMetrics {
    /** 轨道描边宽（两端都算在组件尺寸内）。 */
    const val BORDER: Float = 1f

    /** 滑块与轨道内壁的缝。 */
    const val CAPSULE_PAD: Float = 4f

    /** 参考格宽 = 节距（393dp 屏）。窄屏会压到 51.5，用 [navResolveLayout] 的结果。 */
    const val SLOT_WIDTH: Float = 65.5f

    /** 轨道高（Mimo 13.3% × 393 ≈ 52–54，取 54）。 */
    const val TRACK_HEIGHT: Float = 54f

    /** 选中滑块 48 正圆（比内容高 44 大 4，居中溢出到内边距里）。 */
    const val INDICATOR_SIZE: Float = 48f

    /** 图标边长 20（Mimo 4.94% ≈ 19.4）。 */
    const val TAB_ICON_SIZE: Float = 20f

    /** 训练键直径 63（Mimo FAB 16.0%），比轨道高 9。 */
    const val WORKOUT_SIZE: Float = 63f

    /** 轨道与训练键的间距：**固定 9**，不再弹性拉伸。 */
    const val MIN_GAP: Float = 9f

    /** 组贴屏幕左右的最小留白。 */
    const val SIDE_PADDING: Float = 16f

    /** 组不再变宽的最宽手机（Mimo 440dp）。 */
    const val MAX_VIEWPORT: Float = 440f

    /** 导航目的地数（训练键不算 Tab）。 */
    const val TAB_COUNT: Int = 4

    /** 窄屏压格子的触控下限。 */
    const val MIN_SLOT_WIDTH: Float = 44f

    /** 按下时轨道鼓起比例（FlClash press 弹簧的行程，与几何无关）。 */
    const val TRACK_PRESS_SCALE: Float = 1.03f

    /** 按下时滑块放大比例（lift 弹簧的行程）。 */
    const val INDICATOR_LIFT_SCALE: Float = 1.06f

    /** 越界橡皮筋上限（dp）。 */
    const val MAX_OVERSHOOT: Float = 24f

    /** 橡皮筋软度。 */
    const val RUBBER_SOFTNESS: Float = 0.55f

    /** 起拖判定距离（dp）。 */
    const val DRAG_SLOP: Float = 6f

    /** 甩动投影时长（秒）。 */
    const val THROW_PROJECTION_SECONDS: Float = 0.1f

    /** jelly 形变夹取区间。 */
    const val JELLY_MAX: Float = 0.20f
    const val JELLY_MIN: Float = -0.15f

    /** 刹车项权重。 */
    const val JELLY_BRAKING: Float = 0.15f


    /** 滑块位置静止容差（槽位单位）。 */
    const val SETTLE_EPSILON: Float = 0.01f

    /** 抬起后高亮回落的下限窗口（ms）。 */
    const val HIGHLIGHT_HOLD_BASE: Float = 220f

    /** 高亮回落窗口上限（ms）。 */
    const val HIGHLIGHT_HOLD_MAX: Float = 400f

    /** 参考轨道宽 = 65.5×4 + 4×2 + 1×2 = 272（393dp 屏；窄屏由 [navResolveLayout] 重算）。 */
    const val TRACK_WIDTH: Float = 272f
}

/**
 * 一次布局求解的结果（单位 dp）。
 *
 * v3 的两条规则都依赖可用宽度：≥376dp 组居中、两侧留白随屏宽变；<376dp 压格子保不裁切。
 * 把结果传下去，组件只读不算。
 */
data class NavLayout(
    /** 实际格宽（节距）：320dp 时 51.5，393dp 时 65.5。 */
    val slotWidth: Float = FtNavMetrics.SLOT_WIDTH,
    /** 轨道宽 = slotWidth×4 + 内边距 + 描边。 */
    val trackWidth: Float = FtNavMetrics.TRACK_WIDTH,
    /** 轨道高，恒定 54。 */
    val trackHeight: Float = FtNavMetrics.TRACK_HEIGHT,
    /** 滑块直径，恒定 48。 */
    val indicatorSize: Float = FtNavMetrics.INDICATOR_SIZE,
    /** 图标边长，恒定 20。 */
    val iconSize: Float = FtNavMetrics.TAB_ICON_SIZE,
    /** 训练键直径，恒定 63。 */
    val workoutSize: Float = FtNavMetrics.WORKOUT_SIZE,
    /** 轨道与训练键的间距，恒定 9。 */
    val gap: Float = FtNavMetrics.MIN_GAP,
    /** 组左侧（=右侧）的屏幕留白。 */
    val sideInset: Float = FtNavMetrics.SIDE_PADDING,
) {
    /** 轨道内容宽（扣描边与内边距）：恰好 = slotWidth × 4。 */
    fun contentWidth(): Float =
        trackWidth - FtNavMetrics.BORDER * 2 - FtNavMetrics.CAPSULE_PAD * 2

    /** 轨道内容高：54 − 2 − 8 = 44，滑块 48 上下各溢出 2。 */
    fun contentHeight(): Float =
        trackHeight - FtNavMetrics.BORDER * 2 - FtNavMetrics.CAPSULE_PAD * 2

    /** 组总宽 = 轨道 + 间距 + 训练键（393dp 时为 344）。 */
    fun groupWidth(): Float = trackWidth + gap + workoutSize
}

/**
 * 按可用宽度求解布局（v3 核心，两端同式）。
 *
 * ```
 * W'      = min(W, 440)
 * group   = 272 + 9 + 63 = 344
 * 若 W' − 2×16 ≥ group：  slot = 65.5，sideInset = max(16, (W' − group) / 2)
 * 否则（窄屏）：          slot = (W − 32 − 9 − 63 − 8 − 2) / 4，sideInset = 16
 * ```
 *
 * 320dp：slot 51.5、轨道 216、组 288、两侧 16（320 − 288 = 32 ✓）。
 * 393dp：slot 65.5、轨道 272、组 344、两侧 24.5（与 Mimo 实测一致）。
 */
fun navResolveLayout(availableWidth: Float): NavLayout {
    val viewport = minOf(availableWidth, FtNavMetrics.MAX_VIEWPORT)
    val referenceTrack = FtNavMetrics.SLOT_WIDTH * FtNavMetrics.TAB_COUNT +
        FtNavMetrics.CAPSULE_PAD * 2 + FtNavMetrics.BORDER * 2
    val referenceGroup = referenceTrack + FtNavMetrics.MIN_GAP + FtNavMetrics.WORKOUT_SIZE

    val slot: Float
    val sideInset: Float
    if (viewport - FtNavMetrics.SIDE_PADDING * 2 >= referenceGroup) {
        slot = FtNavMetrics.SLOT_WIDTH
        sideInset = maxOf(FtNavMetrics.SIDE_PADDING, (viewport - referenceGroup) / 2f)
    } else {
        val usable = availableWidth - FtNavMetrics.SIDE_PADDING * 2 -
            FtNavMetrics.MIN_GAP - FtNavMetrics.WORKOUT_SIZE -
            FtNavMetrics.CAPSULE_PAD * 2 - FtNavMetrics.BORDER * 2
        slot = maxOf(FtNavMetrics.MIN_SLOT_WIDTH, usable / FtNavMetrics.TAB_COUNT)
        sideInset = FtNavMetrics.SIDE_PADDING
    }
    return NavLayout(
        slotWidth = slot,
        trackWidth = slot * FtNavMetrics.TAB_COUNT +
            FtNavMetrics.CAPSULE_PAD * 2 + FtNavMetrics.BORDER * 2,
        sideInset = sideInset,
    )
}

/** 软饱和 `sat(x) = 1 − 2/(e^{2x} + 1)`，与 FlClash `saturate` 同式。 */
fun navSaturate(x: Float): Float = 1f - 2f / (exp(2f * x) + 1f)

/**
 * 越界橡皮筋：把「手指越过边界的距离」压成「滑块能走的距离」，值域 (−24, 24)。
 */
fun navRubberBand(overshoot: Float): Float {
    val magnitude = abs(overshoot)
    if (magnitude == 0f) return 0f
    val limit = FtNavMetrics.MAX_OVERSHOOT
    val squeezed = limit * (1f - 1f / (magnitude * FtNavMetrics.RUBBER_SOFTNESS / limit + 1f))
    return if (overshoot < 0f) -squeezed else squeezed
}

/**
 * 形变量：`s = 0.2·sat(|v|/3) − 0.15·sat(braking/25)`，夹在 [−0.15, 0.20]。
 *
 * 形变只作用于**横向**（`scaleX`），竖向恒为 `lift`；观感旋钮只剩 `JELLY_MAX` 与括号里的软饱和尺度。
 */
fun navJellyStretch(velocityInSlots: Float, brakingInSlots: Float): Float {
    val stretch = FtNavMetrics.JELLY_MAX * navSaturate(abs(velocityInSlots) / 3f) -
        FtNavMetrics.JELLY_BRAKING * navSaturate(brakingInSlots / 25f)
    return stretch.coerceIn(FtNavMetrics.JELLY_MIN, FtNavMetrics.JELLY_MAX)
}

/**
 * 横向形变上限：滑块（含 `lift` 放大后）不得超出格宽。
 *
 * 393dp：`65.5 / (48 × 1.06) − 1 = 0.287`，比 `JELLY_MAX`(0.20) 宽，所以上限不生效；
 * 320dp：`51.5 / (48 × 1.06) − 1 = 0.012`，拉伸几乎被压平——**这是有意的**：
 * 窄屏格宽只有 48 的 1.07 倍，再拉就会顶到相邻格。
 *
 * @return 允许的形变量（≥ 0），调用方取 `min(jellyStretch(...), 返回值)`
 */
fun navMaxStretch(lift: Float, indicatorSize: Float, slotWidth: Float): Float {
    if (lift <= 0f || indicatorSize <= 0f) return 0f
    val allowed = slotWidth / (indicatorSize * lift) - 1f
    return if (allowed > 0f) allowed else 0f
}

/** 内容坐标 → 槽位坐标（浮点）。与格宽有关，故显式传入。 */
fun navSlotPositionAt(contentX: Float, slotWidth: Float): Float =
    (contentX - slotWidth / 2f) / slotWidth

/** 内容坐标 → 命中的格下标（按格子整除判定，与 FlClash `indexAt` 同口径）。 */
fun navSlotIndexOf(contentX: Float, slotWidth: Float): Int {
    val raw = floor(contentX / slotWidth).toInt()
    return raw.coerceIn(0, FtNavMetrics.TAB_COUNT - 1)
}

/** 槽位坐标 → 滑块在轨道内的横向偏移（轨道坐标，含描边与内边距）。 */
fun navIndicatorOffsetX(position: Float, slotWidth: Float): Float =
    FtNavMetrics.BORDER + FtNavMetrics.CAPSULE_PAD + position * slotWidth +
        (slotWidth - FtNavMetrics.INDICATOR_SIZE) / 2f

/**
 * 滑块位置（槽位坐标）→ **应该染成主色的那一格**。
 *
 * 「选中态只由滑块表达」（FlClash 路线）。颜色不跟 `currentKey`，否则拖动中会有两枚绿。
 */
fun navLitTabIndex(position: Float): Int =
    position.roundToInt().coerceIn(0, FtNavMetrics.TAB_COUNT - 1)

/**
 * 抬起后高亮回落的等待窗口（ms）：`clamp(220 × |跨格数|, 220, 400)`。
 *
 * `Animatable.animateTo` 在连点被打断时会抛 `CancellationException`，后续回落语句会被跳过，
 * 所以用「按距离缩放的看门狗 + 取消上一个 job」收口。
 */
fun highlightHoldMs(slotDelta: Float): Float {
    val raw = FtNavMetrics.HIGHLIGHT_HOLD_BASE * abs(slotDelta)
    return raw.coerceIn(FtNavMetrics.HIGHLIGHT_HOLD_BASE, FtNavMetrics.HIGHLIGHT_HOLD_MAX)
}

/** 越界夹取：越出 [0, TAB_COUNT−1] 的部分套橡皮筋。 */
fun navClampWithRubberBand(rawPosition: Float, slotWidth: Float): Float {
    val last = (FtNavMetrics.TAB_COUNT - 1).toFloat()
    return when {
        rawPosition < 0f -> navRubberBand(rawPosition * slotWidth) / slotWidth
        rawPosition > last -> last + navRubberBand((rawPosition - last) * slotWidth) / slotWidth
        else -> rawPosition
    }
}

/**
 * 甩动投影：松手速度按 100ms 投影，最多跨一格，并夹在手指所在格 ±1。
 */
fun navProjectThrow(fingerPosition: Float, velocityInSlots: Float): Int {
    val last = FtNavMetrics.TAB_COUNT - 1
    val base = fingerPosition.roundToInt().coerceIn(0, last)
    var target = fingerPosition + velocityInSlots * FtNavMetrics.THROW_PROJECTION_SECONDS
    if (target - base > 1f) target = base + 1f
    if (base - target > 1f) target = base - 1f
    return target.roundToInt().coerceIn(0, last)
}

/** 参考屏（393dp）下的整行占宽：组 344 + 两侧各 24.5 = 393。 */
fun referenceRowWidth(): Float {
    val layout = navResolveLayout(393f)
    return layout.groupWidth() + layout.sideInset * 2
}

/** 窄屏（320dp）下是否放得下（不裁切的判据）。 */
fun fitsNarrowestViewport(): Boolean {
    val layout = navResolveLayout(320f)
    return layout.groupWidth() + layout.sideInset * 2 <= 320f
}
