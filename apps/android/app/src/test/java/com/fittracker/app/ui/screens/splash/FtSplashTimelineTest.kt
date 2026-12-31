package com.fittracker.app.ui.screens.splash

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 启动页环标描绘动效（2 级，750ms 封顶）的时间线映射与跳转门控断言。
 *
 * 纯 JVM 测试（无 Robolectric）：[FtSplashTimeline] 不依赖 Compose / Android。
 * 终帧必须与静态版逐值一致（环满、点径原值、品名全显），
 * 减动效直接终帧且不强制等待，检查慢时停终帧不循环。
 */
class FtSplashTimelineTest {

    private fun assertFrame(
        elapsedMs: Long,
        ring: Float,
        dot: Float,
        nameAlpha: Float,
        finished: Boolean,
        delta: Float = 0.001f,
    ) {
        val frame = FtSplashTimeline.frameAt(elapsedMs)
        assertEquals("ring@$elapsedMs", ring, frame.ringProgress, delta)
        assertEquals("dot@$elapsedMs", dot, frame.dotScale, delta)
        assertEquals("nameAlpha@$elapsedMs", nameAlpha, frame.nameAlpha, delta)
        assertEquals("finished@$elapsedMs", finished, frame.finished)
    }

    @Test
    fun `时间线常量封顶 750ms 且各段有序`() {
        assertEquals(750L, FtSplashTimeline.TOTAL_MS)
        assertEquals(550L, FtSplashTimeline.RING_END_MS)
        assertTrue(FtSplashTimeline.NAME_START_MS < FtSplashTimeline.DOT_START_MS)
        assertTrue(FtSplashTimeline.DOT_START_MS < FtSplashTimeline.RING_END_MS)
        assertTrue(FtSplashTimeline.RING_END_MS < FtSplashTimeline.DOT_END_MS)
        assertTrue(FtSplashTimeline.DOT_END_MS < FtSplashTimeline.TOTAL_MS)
    }

    @Test
    fun `起点全空且未完成`() {
        assertFrame(0L, ring = 0f, dot = 0f, nameAlpha = 0f, finished = false)
        // 负时刻按 0 处理，不产生负进度
        assertFrame(-100L, ring = 0f, dot = 0f, nameAlpha = 0f, finished = false)
    }

    @Test
    fun `环描绘段 easeOutCubic 映射`() {
        // 275ms = 环段中点：easeOutCubic(0.5) = 0.875（扫角 236.25°）
        assertEquals(0.875f, FtSplashTimeline.frameAt(275L).ringProgress, 0.001f)
        // 品名与圆点在环段前半尚未开始
        assertFrame(275L, ring = 0.875f, dot = 0f, nameAlpha = 0f, finished = false)
        // 550ms 环满 270°，但品名未淡完、整体未完成
        val atRingEnd = FtSplashTimeline.frameAt(FtSplashTimeline.RING_END_MS)
        assertEquals(1f, atRingEnd.ringProgress, 0.001f)
        assertFalse(atRingEnd.finished)
        assertTrue(atRingEnd.nameAlpha in 0f..1f && atRingEnd.nameAlpha < 1f)
    }

    @Test
    fun `圆点弹出段过冲后落回终帧点径`() {
        // 弹出起点点径为 0（不绘制）
        assertEquals(0f, FtSplashTimeline.frameAt(FtSplashTimeline.DOT_START_MS).dotScale, 0.001f)
        // 段内过冲大于 1（easeOutBack 峰值约 1.10），但有界
        val overshoot = FtSplashTimeline.frameAt(640L).dotScale
        assertTrue("dot overshoot=$overshoot", overshoot > 1f && overshoot < 1.15f)
        // 段末恰回终帧点径 1
        assertEquals(1f, FtSplashTimeline.frameAt(FtSplashTimeline.DOT_END_MS).dotScale, 0.001f)
    }

    @Test
    fun `品名淡入段 easeOutQuad 映射`() {
        assertEquals(0f, FtSplashTimeline.frameAt(FtSplashTimeline.NAME_START_MS).nameAlpha, 0.001f)
        // 600ms = 淡入段中点：easeOutQuad(0.5) = 0.75
        assertEquals(0.75f, FtSplashTimeline.frameAt(600L).nameAlpha, 0.001f)
    }

    @Test
    fun `750ms 到终帧且之后停终帧不循环`() {
        assertFrame(750L, ring = 1f, dot = 1f, nameAlpha = 1f, finished = true)
        assertFrame(751L, ring = 1f, dot = 1f, nameAlpha = 1f, finished = true)
        assertFrame(60_000L, ring = 1f, dot = 1f, nameAlpha = 1f, finished = true)
        assertEquals(FtSplashTimeline.FINAL_FRAME, FtSplashTimeline.frameAt(750L))
    }

    @Test
    fun `各段进度单调不回退`() {
        var prevRing = 0f
        var prevName = 0f
        for (t in 0L..750L step 25L) {
            val frame = FtSplashTimeline.frameAt(t)
            assertTrue("ring@$t", frame.ringProgress >= prevRing)
            assertTrue("nameAlpha@$t", frame.nameAlpha >= prevName)
            assertTrue("dot@$t", frame.dotScale >= 0f)
            prevRing = frame.ringProgress
            prevName = frame.nameAlpha
        }
    }

    @Test
    fun `最短展示门控取检查与动画较晚者`() {
        // 检查先出结果：未满 750ms 不跳，满 750ms 跳
        assertFalse(FtSplashTimeline.shouldNavigate(0L, loginResolved = true, reduceMotion = false))
        assertFalse(FtSplashTimeline.shouldNavigate(749L, loginResolved = true, reduceMotion = false))
        assertTrue(FtSplashTimeline.shouldNavigate(750L, loginResolved = true, reduceMotion = false))
        // 检查慢：动画播完也停终帧等待，检查一出结果即跳
        assertFalse(FtSplashTimeline.shouldNavigate(5_000L, loginResolved = false, reduceMotion = false))
        assertTrue(FtSplashTimeline.shouldNavigate(5_000L, loginResolved = true, reduceMotion = false))
        // 还需等待时长
        assertEquals(750L, FtSplashTimeline.remainingWaitMs(0L, reduceMotion = false))
        assertEquals(250L, FtSplashTimeline.remainingWaitMs(500L, reduceMotion = false))
        assertEquals(0L, FtSplashTimeline.remainingWaitMs(750L, reduceMotion = false))
        assertEquals(0L, FtSplashTimeline.remainingWaitMs(5_000L, reduceMotion = false))
    }

    @Test
    fun `减动效直接终帧且不强制等待`() {
        assertTrue(FtSplashTimeline.isReduceMotion(0f))
        assertFalse(FtSplashTimeline.isReduceMotion(1f))
        assertFalse(FtSplashTimeline.isReduceMotion(0.5f))

        assertEquals(FtSplashTimeline.FINAL_FRAME, FtSplashTimeline.frameAt(0L, reduceMotion = true))
        assertEquals(FtSplashTimeline.FINAL_FRAME, FtSplashTimeline.frameAt(300L, reduceMotion = true))
        // 检查出结果即跳，不等 750ms；检查未出结果仍不跳
        assertTrue(FtSplashTimeline.shouldNavigate(0L, loginResolved = true, reduceMotion = true))
        assertFalse(FtSplashTimeline.shouldNavigate(0L, loginResolved = false, reduceMotion = true))
        assertEquals(0L, FtSplashTimeline.remainingWaitMs(0L, reduceMotion = true))
    }
}
