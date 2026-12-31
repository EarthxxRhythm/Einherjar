package com.fittracker.app.ui.components

import kotlin.math.abs

/**
 * 底部表层档位几何（设计系统 v2，docs/ui/design-system-v2.md §5）。
 *
 * 纯函数、双端同构：与鸿蒙 `common/utils/SheetGeometry.ets` 逐行对应，
 * 改一侧必须改另一侧（本文件有单测守契约）。
 *
 * 档位规则（源自 FlClash/prism_ui 实测）：
 *  - 内容高 ≤ 视图高 56%：单档 = 内容高（体重面板这类短面板）；
 *  - 内容更高：两档 56% / 90%（内容不足 90% 时上档 = 内容高）；
 *  - 松手按速度投影落位：投影高 = 当前高 − 速度 × 0.18s（速度向下为正），
 *    取最近档；投影跌破下档 55% 或下甩速度超阈值 → 关闭（返回 -1）。
 */
internal object FtSheetGeometry {

    /** 下档占视图高比例（9/16）。 */
    const val DETENT_LOW = 0.5625f

    /** 上档占视图高比例。 */
    const val DETENT_HIGH = 0.9f

    /** 投影时长（秒）：松手速度折算成位移。 */
    const val PROJECTION_SECONDS = 0.18f

    /** 关闭判定：投影高低于下档的这个比例即关闭。 */
    const val DISMISS_FRACTION = 0.55f

    /** 关闭判定：下甩速度（dp/s）超过即关闭，与位置无关。 */
    const val DISMISS_VELOCITY = 1200f

    /** 上拉越过上档的橡皮筋上限（dp）。 */
    const val OVERSHOOT_LIMIT = 24f

    /** 档位高度表（升序）。视图/内容不可知时返回空表，调用方不吸附。 */
    fun detents(viewHeight: Float, contentHeight: Float): List<Float> {
        if (viewHeight <= 0f || contentHeight <= 0f) return emptyList()
        val low = viewHeight * DETENT_LOW
        if (contentHeight <= low) return listOf(contentHeight)
        val high = minOf(viewHeight * DETENT_HIGH, contentHeight)
        return if (high > low) listOf(low, high) else listOf(low)
    }

    /**
     * 松手落位：返回档位下标，-1 = 关闭。
     * [velocityY] 向下为正（dp/s）。单档面板只有「回位 / 关闭」两种结果。
     */
    fun resolveDetent(currentHeight: Float, velocityY: Float, detents: List<Float>): Int {
        if (detents.isEmpty()) return -1
        if (velocityY > DISMISS_VELOCITY) return -1
        val projected = currentHeight - velocityY * PROJECTION_SECONDS
        if (projected < detents[0] * DISMISS_FRACTION) return -1
        var bestIndex = 0
        var bestDistance = abs(projected - detents[0])
        for (i in 1 until detents.size) {
            val distance = abs(projected - detents[i])
            if (distance < bestDistance) {
                bestIndex = i
                bestDistance = distance
            }
        }
        return bestIndex
    }

    /**
     * 拖动中的显示高：下档以下 1:1 跟手（往关闭方向），
     * 上档以上橡皮筋衰减，永不越过上档 + 上限。
     */
    fun clampHeight(height: Float, detents: List<Float>): Float {
        if (detents.isEmpty()) return height
        val top = detents[detents.size - 1]
        if (height <= top) return maxOf(height, 0f)
        val overshoot = height - top
        val limit = OVERSHOOT_LIMIT
        return top + limit * (1f - 1f / (overshoot * 0.55f / limit + 1f))
    }

    /** 遮罩不透明度系数：面板越接近关闭越透（0..1，乘基准遮罩色）。 */
    fun scrimFraction(currentHeight: Float, detents: List<Float>): Float {
        if (detents.isEmpty() || detents[0] <= 0f) return 1f
        return (currentHeight / detents[0]).coerceIn(0f, 1f)
    }
}
