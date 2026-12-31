package com.fittracker.app.ui.components

/**
 * 分段控件「选中块」几何计算的纯函数层（鸿蒙 `common/utils/SegmentGeometry.ets` 的逐行同构实现）。
 *
 * 指示器矩形只取决于「项数 / 各项宽度 / 间距 / 选中索引」，与 Compose 渲染无关：
 * - 双端共用同一套公式，改一侧必须改另一侧；
 * - 能在 JVM 上单测（见 `FtSegmentGeometryTest`）。
 *
 * 边界：任何不可确定的情况（未测量完成、索引越界、算得负宽）一律返回 [FtSegmentRect.EMPTY]，
 * 调用方据此隐藏指示器。不要返回近似值——否则进入页面时滑块会从 0 飞到选中项。
 */
internal data class FtSegmentRect(val offsetX: Float, val width: Float) {
    companion object {
        /** 零矩形：几何不可知。 */
        val EMPTY = FtSegmentRect(0f, 0f)
    }
}

internal object FtSegmentGeometry {

    /**
     * 等分场景：n 项等宽铺满 [trackWidth]，相邻项间隔 [gap]。
     *
     * 恒等式：`offsetX(n-1) + width == trackWidth`（n 项宽 + (n-1) 个间隔 = 轨道宽）。
     */
    fun resolveEven(n: Int, trackWidth: Float, gap: Float, index: Int): FtSegmentRect {
        if (n <= 0 || index < 0 || index >= n || trackWidth <= 0f) return FtSegmentRect.EMPTY
        val width = (trackWidth - gap * (n - 1)) / n
        if (width <= 0f) return FtSegmentRect.EMPTY
        return FtSegmentRect((width + gap) * index, width)
    }

    /**
     * 自适应场景：各项宽度由内容决定，[itemWidths] 为逐项实测宽度。
     *
     * 偏移是前序项宽与间距的累加——不能用「平均宽 × index」近似。
     */
    fun resolveMeasured(itemWidths: List<Float>, gap: Float, index: Int): FtSegmentRect {
        if (index < 0 || index >= itemWidths.size) return FtSegmentRect.EMPTY
        val width = itemWidths[index]
        if (width <= 0f) return FtSegmentRect.EMPTY
        var offsetX = 0f
        for (i in 0 until index) {
            val itemWidth = itemWidths[i]
            // 尚有项未测量完成：整体几何不可信，隐藏而不是画在半路。
            if (itemWidth <= 0f) return FtSegmentRect.EMPTY
            offsetX += itemWidth + gap
        }
        return FtSegmentRect(offsetX, width)
    }
}

// ── 透镜拖动（设计系统 v2，docs/ui/design-system-v2.md §5）──────────────────
//
// 分段透镜与底栏滑块的区别：松手按**手指位置**落位，不做甩动投影——
// 分段是就近切换，甩过头反而要回拖。形变公式与底栏 jelly 同源。
// 与鸿蒙 SegmentGeometry.ets 同段逐行同构，改一侧必须改另一侧。

internal object FtSegmentLens {

    /** 越界橡皮筋上限（dp）：手指越界再远，透镜中心最多越界这么多。 */
    const val OVERSHOOT_LIMIT = 24f

    /** 橡皮筋软度：越大越「硬」。与底栏同值。 */
    const val RUBBER_SOFTNESS = 0.55f

    /** 果冻形变上限/下限/刹车系数：与底栏 JELLY_* 同值。 */
    const val JELLY_MAX = 0.20f
    const val JELLY_MIN = -0.15f
    const val JELLY_BRAKING = 0.15f

    private fun saturate(x: Float): Float =
        (1.0 - 2.0 / (kotlin.math.exp(2.0 * x) + 1.0)).toFloat()

    /**
     * 内容坐标 x → 最近项下标（按项中心判定，越界夹到首/末项）。
     * 几何不可知（空表/未测量）返回 -1，调用方不提交。
     */
    fun resolveIndexAtX(itemWidths: List<Float>, gap: Float, x: Float): Int {
        if (itemWidths.isEmpty()) return -1
        var offsetX = 0f
        var bestIndex = -1
        var bestDistance = 0f
        for (i in itemWidths.indices) {
            val width = itemWidths[i]
            if (width <= 0f) return -1
            val center = offsetX + width / 2f
            val distance = kotlin.math.abs(x - center)
            if (bestIndex < 0 || distance < bestDistance) {
                bestIndex = i
                bestDistance = distance
            }
            offsetX += width + gap
        }
        return bestIndex
    }

    /**
     * 透镜中心夹取：轨道内 1:1 跟手，越界走橡皮筋衰减（永不越界超过上限）。
     * [trackWidth] 为内容宽（不含容器 padding）。
     */
    fun clampLensCenter(centerX: Float, lensWidth: Float, trackWidth: Float): Float {
        val minCenter = lensWidth / 2f
        val maxCenter = trackWidth - lensWidth / 2f
        if (maxCenter < minCenter) return trackWidth / 2f
        if (centerX < minCenter) return minCenter - rubberBand(minCenter - centerX)
        if (centerX > maxCenter) return maxCenter + rubberBand(centerX - maxCenter)
        return centerX
    }

    private fun rubberBand(overshoot: Float): Float {
        if (overshoot <= 0f) return 0f
        val limit = OVERSHOOT_LIMIT
        return limit * (1f - 1f / (overshoot * RUBBER_SOFTNESS / limit + 1f))
    }

    /**
     * 果冻形变量 s：宽 ×(1+s)、高 ×(1−0.7s)（面积近似守恒）。
     * 速度单位「项/秒」；刹车（速度幅值缩短）时 s 转负，透镜变高变窄地回弹。
     */
    fun jellyStretch(velocityInItems: Float, brakingInItems: Float): Float {
        val stretch = JELLY_MAX * saturate(kotlin.math.abs(velocityInItems) / 3f) -
            JELLY_BRAKING * saturate(brakingInItems / 25f)
        return stretch.coerceIn(JELLY_MIN, JELLY_MAX)
    }
}
