package com.fittracker.app.ui.components

import com.fittracker.app.ui.theme.FtMotion
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI
import kotlin.math.abs

/**
 * 底部导航 F1 的几何、布局规则与手势纯函数契约。
 *
 * 这些数字不是「实现细节」，是**用户验收项**（F1 规格）：390dp 参考屏轨道 262×60、
 * 节距 62、滑块 48、图标 22、训练键 60、间距 10、两侧 29；320dp 压格子到 51 不裁切。
 * 断言写在这里，改动常量时测试先红，避免「改一端忘另一端」。
 *
 * 与鸿蒙 `NavBarGeometry.ets` 的逐值一致由 `tools/check-nav-parity.test.mjs` 把关。
 */
class FtNavGeometryTest {

    // ── 几何常量（F1 规格 §2） ──────────────────────────────────

    @Test
    fun `几何常量与规格逐值一致`() {
        // F1 @ 390dp：轨道 262×60、节距 62、滑块 48、图标 22、训练键 60、间距 10、两侧 29
        // 2026-12-26 去描边柔阴影（docs/ui/bottom-nav.md §0）：BORDER=0，原描边并入内边距。
        assertEquals(0f, FtNavMetrics.BORDER, 0f)
        assertEquals(7f, FtNavMetrics.CAPSULE_PAD, 0f)
        assertEquals(6f, FtNavMetrics.CAPSULE_PAD_VERTICAL, 0f)
        assertEquals(62f, FtNavMetrics.SLOT_WIDTH, 0f)
        assertEquals(60f, FtNavMetrics.TRACK_HEIGHT, 0f)
        assertEquals(48f, FtNavMetrics.INDICATOR_SIZE, 0f)
        assertEquals(22f, FtNavMetrics.TAB_ICON_SIZE, 0f)
        assertEquals(32f, FtNavMetrics.WORKOUT_ICON_SIZE, 0f) // 2026-12-26 用户要求 26→32
        assertEquals(22f, FtNavMetrics.BOTTOM_INSET, 0f)
        assertEquals(60f, FtNavMetrics.WORKOUT_SIZE, 0f)
        assertEquals(10f, FtNavMetrics.MIN_GAP, 0f)
        assertEquals(16f, FtNavMetrics.SIDE_PADDING, 0f)
        assertEquals(440f, FtNavMetrics.MAX_VIEWPORT, 0f)
        assertEquals(262f, FtNavMetrics.TRACK_WIDTH, 0f)
        assertEquals(4, FtNavMetrics.TAB_COUNT)
    }

    /** 轨道宽必须**推导得出**：4 格 + 两侧描边 + 两侧内边距。 */
    @Test
    fun `轨道宽等于四格加两侧描边与内边距`() {
        val derived = FtNavMetrics.SLOT_WIDTH * FtNavMetrics.TAB_COUNT +
            FtNavMetrics.BORDER * 2 + FtNavMetrics.CAPSULE_PAD * 2
        assertEquals(FtNavMetrics.TRACK_WIDTH, derived, 0f)
        assertEquals(262f, derived, 0f)
    }

    @Test
    fun `轨道内容高等于轨道高减描边与内边距`() {
        // 60 − 2 − 10 = 48（恰为单 Tab 高）
        assertEquals(48f, navResolveLayout(390f).contentHeight(), 0f)
        assertEquals(
            FtNavMetrics.TRACK_HEIGHT - FtNavMetrics.BORDER * 2 - FtNavMetrics.CAPSULE_PAD_VERTICAL * 2,
            navResolveLayout(390f).contentHeight(),
            0f,
        )
    }

    /**
     * 滑块 48 与内容高 48 的关系：F1 起两者相等，滑块在胶囊内上下各留 6dp。
     */
    @Test
    fun `滑块与内容区同高且小于轨道`() {
        val layout = navResolveLayout(390f)
        assertEquals(0f, layout.indicatorSize - layout.contentHeight(), 0f)
        assertTrue("滑块不得高于轨道", layout.indicatorSize < layout.trackHeight)
        assertTrue("滑块必须明显大于图标", layout.indicatorSize > layout.iconSize * 2)
    }

    // ── 布局规则：组居中 + 窄屏压格子 ───────────────────────────

    @Test
    fun `390dp 参考屏：格 62、轨道 262、组 332、两侧 29`() {
        val layout = navResolveLayout(390f)
        assertEquals(62f, layout.slotWidth, 0.001f)
        assertEquals(262f, layout.trackWidth, 0.001f)
        assertEquals(332f, layout.groupWidth(), 0.001f)
        assertEquals(29f, layout.sideInset, 0.001f)
        // 自洽：390 − 332 = 58 → 两侧各 29（整组居中）
        assertEquals(390f, layout.groupWidth() + layout.sideInset * 2, 0.001f)
        assertEquals(390f, referenceRowWidth(), 0.001f)
        // 内容宽恰好四格
        assertEquals(248f, layout.contentWidth(), 0.001f)
        assertEquals(4 * 62f, layout.contentWidth(), 0.001f)
    }

    @Test
    fun `320dp 窄屏压格子：格 51、轨道 218、两侧 16、不裁切`() {
        val layout = navResolveLayout(320f)
        assertEquals(51f, layout.slotWidth, 0.001f)
        assertEquals(218f, layout.trackWidth, 0.001f)
        assertEquals(288f, layout.groupWidth(), 0.001f)
        assertEquals(16f, layout.sideInset, 0.001f)
        assertEquals(320f, layout.groupWidth() + layout.sideInset * 2, 0.001f)
        assertTrue("压完仍须 ≥ 触控下限 44", layout.slotWidth >= FtNavMetrics.MIN_SLOT_WIDTH)
        assertTrue(fitsNarrowestViewport())
        assertEquals(204f, layout.contentWidth(), 0.001f)
        assertEquals(4 * 51f, layout.contentWidth(), 0.001f)
    }

    @Test
    fun `422dp 实测机与 440 以上：两侧 45 与 54，组不再变宽`() {
        val measured = navResolveLayout(422f)
        assertEquals(62f, measured.slotWidth, 0.001f)
        assertEquals(45f, measured.sideInset, 0.001f)

        val capped = navResolveLayout(440f)
        assertEquals(54f, capped.sideInset, 0.001f)

        // 超宽屏：组宽不变、留白停在 440 对应的 54
        val wide = navResolveLayout(600f)
        assertEquals(262f, wide.trackWidth, 0.001f)
        assertEquals(54f, wide.sideInset, 0.001f)
        assertEquals(332f, wide.groupWidth(), 0.001f)
    }

    @Test
    fun `364dp 是居中与压格子的分界`() {
        // 364 − 32 = 332 = 组宽 → 刚好走「居中」，两侧恰好 16
        val boundary = navResolveLayout(364f)
        assertEquals(62f, boundary.slotWidth, 0.001f)
        assertEquals(16f, boundary.sideInset, 0.001f)

        val below = navResolveLayout(363f)
        assertTrue("分界以下必须压格子", below.slotWidth < FtNavMetrics.SLOT_WIDTH)
        assertEquals(16f, below.sideInset, 0.001f)
    }

    // ── 滑块几何 ────────────────────────────────────────────────

    @Test
    fun `滑块偏移按槽位线性递增且格内居中`() {
        val slot = FtNavMetrics.SLOT_WIDTH
        // 第 1 格：1(描边) + 6(内边距) + 0 + (62−48)/2 = 14
        assertEquals(14f, navIndicatorOffsetX(0f, slot), 1e-4f)
        assertEquals(14f + slot, navIndicatorOffsetX(1f, slot), 1e-4f)
        assertEquals(14f + slot * 3, navIndicatorOffsetX(3f, slot), 1e-4f)

        // 末格右缘 = 偏移 + 48 = 轨道宽 − 描边 − 内边距 − (格−滑块)/2
        val layout = navResolveLayout(390f)
        val rightEdge = navIndicatorOffsetX(3f, slot) + layout.indicatorSize
        assertEquals(
            layout.trackWidth - FtNavMetrics.BORDER - FtNavMetrics.CAPSULE_PAD -
                (slot - layout.indicatorSize) / 2f,
            rightEdge,
            1e-4f,
        )

        // 320 压格子后同式（格 51 → 首格 1+6+(51−48)/2 = 8.5）
        val narrow = navResolveLayout(320f)
        assertEquals(8.5f, navIndicatorOffsetX(0f, narrow.slotWidth), 1e-4f)
    }

    @Test
    fun `槽位坐标与命中下标互为逆运算`() {
        for (slot in listOf(FtNavMetrics.SLOT_WIDTH, navResolveLayout(320f).slotWidth)) {
            for (i in 0 until FtNavMetrics.TAB_COUNT) {
                val centerX = i * slot + slot / 2f
                assertEquals("slot=$slot i=$i", i.toFloat(), navSlotPositionAt(centerX, slot), 1e-4f)
                assertEquals("slot=$slot i=$i", i, navSlotIndexOf(centerX, slot))
            }
            // 越界一律夹到端点，不返回 −1 / 4
            assertEquals(0, navSlotIndexOf(-40f, slot))
            assertEquals(3, navSlotIndexOf(9_999f, slot))
        }
    }

    // ── 橡皮筋 ──────────────────────────────────────────────────

    @Test
    fun `越界橡皮筋单调递增且永不达到上限`() {
        var previous = 0f
        listOf(1f, 5f, 20f, 60f, 200f, 2_000f).forEach { overshoot ->
            val pulled = navRubberBand(overshoot)
            assertTrue("拉得越多走越多: $overshoot", pulled > previous)
            assertTrue("不得超过 24vp: $overshoot -> $pulled", pulled < FtNavMetrics.MAX_OVERSHOOT)
            previous = pulled
        }
        assertEquals(0f, navRubberBand(0f), 0f)
        assertEquals(-navRubberBand(8f), navRubberBand(-8f), 1e-6f)
    }

    @Test
    fun `越界夹取在两侧都不超出上限`() {
        val slot = FtNavMetrics.SLOT_WIDTH
        val left = navClampWithRubberBand(-10f, slot)
        assertTrue("左越界最多 −24/格", left > -FtNavMetrics.MAX_OVERSHOOT / slot)
        assertTrue(left < 0f)

        val right = navClampWithRubberBand(9f, slot)
        val last = (FtNavMetrics.TAB_COUNT - 1).toFloat()
        assertTrue(right > last)
        assertTrue(right < last + FtNavMetrics.MAX_OVERSHOOT / slot)

        assertEquals(1.5f, navClampWithRubberBand(1.5f, slot), 0f)
    }

    // ── 形变 ────────────────────────────────────────────────────

    @Test
    fun `形变静止为零快拖拉长急刹压扁且全部落在夹取区间`() {
        assertEquals(0f, navJellyStretch(0f, 0f), 1e-6f)
        assertTrue("快 → 拉长", navJellyStretch(40f, 0f) > 0f)
        assertTrue("刹车 → 压扁", navJellyStretch(0f, 400f) < 0f)

        val samples = listOf(-50f, -3f, 0f, 3f, 50f)
        samples.forEach { v ->
            val s = navJellyStretch(v, 120f)
            assertTrue("下界 -0.15: v=$v s=$s", s >= FtNavMetrics.JELLY_MIN - 1e-6f)
            assertTrue("上界 0.20: v=$v s=$s", s <= FtNavMetrics.JELLY_MAX + 1e-6f)
        }
        assertEquals(FtNavMetrics.JELLY_MAX, navJellyStretch(10_000f, 0f), 1e-4f)
    }

    // ── 横向形变夹取（v4：竖向不再参与 jelly） ─────────────────

    /**
     * 横向拉伸必须夹到不超格宽；竖向恒为 `lift`，所以滑块高度固定 48、永不出条。
     *
     * v4（2026-12-05）之前是 `高 ×(1 − 1.4s)`：刹车时 48 → 58，高出 60 的轨道，
     * 滑块会「冲出导航栏」。用户决定只保留横向形变。
     */
    @Test
    fun `横向形变夹在格宽内且竖向不再变化`() {
        val lift = FtNavMetrics.INDICATOR_LIFT_SCALE
        val size = FtNavMetrics.INDICATOR_SIZE

        // 390dp：格 62 比「48 × 1.06」宽 → 上限 0.218 > JELLY_MAX(0.20)，不夹
        val wide = navResolveLayout(390f)
        val wideMax = navMaxStretch(lift, size, wide.slotWidth)
        assertEquals(0.2184f, wideMax, 0.001f)
        assertTrue("宽屏不该夹住形变", wideMax > FtNavMetrics.JELLY_MAX)

        // 320dp：格 51 只比 50.88 宽一点 → 上限 0.002，拉伸几乎被压平
        val narrow = navResolveLayout(320f)
        val narrowMax = navMaxStretch(lift, size, narrow.slotWidth)
        assertEquals(0.0024f, narrowMax, 0.001f)

        // 任何格宽下：形变后的实际宽度都不得超出格宽
        for (width in listOf(320f, 360f, 390f, 422f, 440f)) {
            val layout = navResolveLayout(width)
            val max = navMaxStretch(lift, size, layout.slotWidth)
            val s = minOf(FtNavMetrics.JELLY_MAX, max)
            val rendered = size * lift * (1f + s)
            assertTrue(
                "w=$width 时滑块宽 $rendered 超出格宽 ${layout.slotWidth}",
                rendered <= layout.slotWidth + 1e-3f,
            )
        }

        // 竖向只有 lift：48 × 1.06 = 50.88 < 轨道 60，按压态也不会出条
        val tallest = size * lift
        assertEquals(50.88f, tallest, 0.01f)
        assertTrue("按压态也不得出条", tallest < FtNavMetrics.TRACK_HEIGHT)
    }

    // ── 选中染色归属（只由滑块表达） ─────────────────────────────

    /**
     * 滑块位置 → 唯一被染成纯白的那一格。
     *
     * 「两个选中」的回归守卫：颜色必须由滑块位置驱动，不能由提交值 `currentRouteId` 驱动。
     */
    @Test
    fun `染色归属跟着滑块中心落在哪一格`() {
        for (i in 0 until FtNavMetrics.TAB_COUNT) {
            assertEquals(i, navLitTabIndex(i.toFloat()))
        }
        assertEquals(0, navLitTabIndex(0.49f))
        assertEquals(1, navLitTabIndex(0.51f))
        assertEquals(1, navLitTabIndex(1.4f))
        assertEquals(2, navLitTabIndex(1.6f))
        assertEquals(0, navLitTabIndex(-0.4f))
        assertEquals(3, navLitTabIndex(3.3f))
        assertEquals(3, navLitTabIndex(9f))
        (-50..400).forEach { i ->
            val lit = navLitTabIndex(i / 100f)
            assertTrue("越界：pos=${i / 100f} → $lit", lit in 0 until FtNavMetrics.TAB_COUNT)
        }
    }

    // ── 甩动 ────────────────────────────────────────────────────

    @Test
    fun `甩动最多跨一格并夹在手指格正负一格`() {
        assertEquals(2, navProjectThrow(1f, 100f))
        assertEquals(0, navProjectThrow(1f, -100f))
        assertEquals(1, navProjectThrow(1.4f, 0f))
        assertEquals(0, navProjectThrow(-0.8f, 0f))
        assertEquals(3, navProjectThrow(3.6f, 0f))
        assertEquals(1, navProjectThrow(1f, 1f))
    }

    // ── 高亮回落窗口 ────────────────────────────────────────────

    @Test
    fun `高亮回落窗口按格数缩放并夹取在 220 到 400`() {
        assertEquals(220f, highlightHoldMs(0f), 0f)
        assertEquals(220f, highlightHoldMs(1f), 0f)
        assertEquals(220f, highlightHoldMs(-1f), 0f)
        assertEquals(330f, highlightHoldMs(1.5f), 0f)
        assertEquals(400f, highlightHoldMs(2f), 0f)
        assertEquals(400f, highlightHoldMs(3f), 0f)
        assertEquals(400f, highlightHoldMs(-9f), 0f)
        assertTrue(FtNavMetrics.HIGHLIGHT_HOLD_BASE <= FtNavMetrics.HIGHLIGHT_HOLD_MAX)
    }

    // ── 弹簧与降级 ──────────────────────────────────────────────

    @Test
    fun `弹簧刚度与自然周期自洽`() {
        assertStiffness(FtMotion.NAV_SPRING_TRAVEL_STIFFNESS, 0.40f)
        assertStiffness(FtMotion.NAV_SPRING_PRESS_STIFFNESS, 0.356f)
        assertStiffness(FtMotion.NAV_SPRING_LIFT_STIFFNESS, 0.25f)
        assertStiffness(FtMotion.NAV_SPRING_JELLY_STIFFNESS, 0.63f)
        assertStiffness(FtMotion.NAV_SPRING_TRACK_STIFFNESS, 0.12f)
        assertStiffness(FtMotion.NAV_SPRING_FOLLOW_STIFFNESS, 0.196f)

        assertTrue("阻尼比必须在 (0, 1]", FtMotion.NAV_SPRING_TRAVEL_DAMPING in 0f..1f)
        assertTrue(FtMotion.NAV_SPRING_LIFT_DAMPING == 1f)
        assertTrue(FtMotion.NAV_SPRING_TRACK_DAMPING == 1f)
    }

    private fun assertStiffness(stiffness: Float, expectedPeriodSeconds: Float) {
        val period = 2 * PI / kotlin.math.sqrt(stiffness.toDouble())
        assertEquals(
            "stiffness=$stiffness 对应 T≈${period}s",
            expectedPeriodSeconds.toDouble(),
            period,
            expectedPeriodSeconds * 0.05,
        )
        assertTrue(abs(period - expectedPeriodSeconds) / expectedPeriodSeconds < 0.05)
    }

    @Test
    fun `系统动画缩放为零即减少动画`() {
        assertTrue(isReduceMotion(0f))
        assertEquals(false, isReduceMotion(1f))
        assertEquals(false, isReduceMotion(0.5f))
        assertTrue(FtMotion.DURATION_NAV_REDUCED <= 150)
    }
}
