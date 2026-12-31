package com.fittracker.app.ui.components

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * 底部表层档位几何契约测试（设计系统 v2）。
 *
 * 与鸿蒙 `common/utils/SheetGeometry.ets` 同公式——本文件失败即双端都错。
 */
class FtSheetGeometryTest {

    private val eps = 1e-3f

    @Test
    fun `短内容单档等于内容高`() {
        // 视图 800，下档线 450；内容 380 → 单档
        assertEquals(listOf(380f), FtSheetGeometry.detents(800f, 380f))
    }

    @Test
    fun `高内容两档为五十六与九十`() {
        val detents = FtSheetGeometry.detents(800f, 1000f)
        assertEquals(450f, detents[0], eps)
        assertEquals(720f, detents[1], eps)
    }

    @Test
    fun `内容介于两档之间时上档等于内容高`() {
        val detents = FtSheetGeometry.detents(800f, 600f)
        assertEquals(450f, detents[0], eps)
        assertEquals(600f, detents[1], eps)
    }

    @Test
    fun `几何不可知返回空表`() {
        assertEquals(emptyList<Float>(), FtSheetGeometry.detents(0f, 380f))
        assertEquals(emptyList<Float>(), FtSheetGeometry.detents(800f, 0f))
    }

    @Test
    fun `松手无速度落最近档`() {
        val detents = listOf(450f, 720f)
        assertEquals(0, FtSheetGeometry.resolveDetent(500f, 0f, detents))
        assertEquals(1, FtSheetGeometry.resolveDetent(650f, 0f, detents))
    }

    @Test
    fun `上甩投影跨过中点升档 下甩投影跌破阈值关闭`() {
        val detents = listOf(450f, 720f)
        // 当前 500、上甩 800dp/s → 投影 500+144=644 → 上档
        assertEquals(1, FtSheetGeometry.resolveDetent(500f, -800f, detents))
        // 当前 450、下甩 1100dp/s → 投影 252 < 450*0.55=247.5? 252>247.5 回下档
        assertEquals(0, FtSheetGeometry.resolveDetent(450f, 1100f, detents))
        // 当前 400、下甩 1100 → 投影 202 < 247.5 关闭
        assertEquals(-1, FtSheetGeometry.resolveDetent(400f, 1100f, detents))
    }

    @Test
    fun `下甩超速直接关闭 单档只有回位或关闭`() {
        assertEquals(-1, FtSheetGeometry.resolveDetent(720f, 1300f, listOf(450f, 720f)))
        assertEquals(0, FtSheetGeometry.resolveDetent(350f, 0f, listOf(380f)))
        assertEquals(-1, FtSheetGeometry.resolveDetent(150f, 0f, listOf(380f)))
    }

    @Test
    fun `拖动夹取 上档以上橡皮筋且不超上限`() {
        val detents = listOf(450f, 720f)
        assertEquals(300f, FtSheetGeometry.clampHeight(300f, detents), eps)
        val pulled = FtSheetGeometry.clampHeight(2000f, detents)
        assertEquals(true, pulled > 720f && pulled < 720f + FtSheetGeometry.OVERSHOOT_LIMIT)
        assertEquals(0f, FtSheetGeometry.clampHeight(-50f, detents), eps)
    }

    @Test
    fun `遮罩系数随面板高度线性且夹界`() {
        val detents = listOf(400f)
        assertEquals(1f, FtSheetGeometry.scrimFraction(400f, detents), eps)
        assertEquals(0.5f, FtSheetGeometry.scrimFraction(200f, detents), eps)
        assertEquals(1f, FtSheetGeometry.scrimFraction(600f, detents), eps)
        assertEquals(0f, FtSheetGeometry.scrimFraction(0f, detents), eps)
    }
}
