package com.fittracker.app.ui.screens.splash

/**
 * 启动页环标描绘动效（2 级）的时间线与跳转门控——纯函数，无 Compose / Android 依赖，
 * 可在 JVM 上直接断言（`FtSplashTimelineTest`）。
 *
 * 时间线（总封顶 [TOTAL_MS] = 750ms，三段重叠、终帧与静态版逐值一致）：
 * - 环描绘：0 → [RING_END_MS]（550ms），easeOutCubic，扫角 0 → 270°；
 * - 圆点弹出：[DOT_START_MS] → [DOT_END_MS]（480 → 680ms），easeOutBack，
 *   点径比例 0 → 约 1.10（过冲）→ 1；
 * - 品名淡入：[NAME_START_MS] → [TOTAL_MS]（450 → 750ms），
 *   「菲特」与「FITTRACKER」共用同一 alpha，easeOutQuad。
 *
 * 门控：登录检查与动画并行，跳转取较晚者——即最短展示 [TOTAL_MS]；
 * 检查更慢时停在终帧等待，不循环、不重播。减动效（系统动画缩放为 0）时
 * 直接终帧且不强制等待（[remainingWaitMs] = 0）。
 */
object FtSplashTimeline {

    /** 动效总时长 / 最短展示（ms）。 */
    const val TOTAL_MS: Long = 750L

    /** 环描绘结束时刻（ms）：0 → 270°。 */
    const val RING_END_MS: Long = 550L

    /** 圆点弹出起始时刻（ms），与环描绘尾段重叠。 */
    const val DOT_START_MS: Long = 480L

    /** 圆点弹出结束时刻（ms），过冲后落回终帧点径。 */
    const val DOT_END_MS: Long = 680L

    /** 品名淡入起始时刻（ms）。 */
    const val NAME_START_MS: Long = 450L

    /**
     * 某一时刻的绘制参数。
     *
     * @param ringProgress 环描绘进度 0..1（扫角 = 270° × 此值）
     * @param dotScale 圆点点径比例，0 = 不绘制，1 = 终帧，弹出过冲时略大于 1
     * @param nameAlpha 品名（主名 + 辅名）不透明度 0..1
     * @param finished 是否已到终帧（减动效时恒为 true）
     */
    data class Frame(
        val ringProgress: Float,
        val dotScale: Float,
        val nameAlpha: Float,
        val finished: Boolean,
    )

    /** 终帧：与静态版逐值一致（环满 270°、点径原值、品名全显）。 */
    val FINAL_FRAME: Frame = Frame(
        ringProgress = 1f,
        dotScale = 1f,
        nameAlpha = 1f,
        finished = true,
    )

    /** 减少动画判据：系统「动画程序时长缩放」为 0（与底栏 `isReduceMotion` 同口径）。 */
    fun isReduceMotion(animatorDurationScale: Float): Boolean = animatorDurationScale == 0f

    /**
     * [elapsedMs] 时刻的帧。负值按 0 处理；超过 [TOTAL_MS] 停在终帧（不循环）；
     * [reduceMotion] 时任何时刻都是终帧。
     */
    fun frameAt(elapsedMs: Long, reduceMotion: Boolean = false): Frame {
        if (reduceMotion) return FINAL_FRAME
        val t = elapsedMs.coerceAtLeast(0L)
        if (t >= TOTAL_MS) return FINAL_FRAME
        return Frame(
            ringProgress = easeOutCubic(segment(t, 0L, RING_END_MS)),
            dotScale = easeOutBack(segment(t, DOT_START_MS, DOT_END_MS)),
            nameAlpha = easeOutQuad(segment(t, NAME_START_MS, TOTAL_MS)),
            finished = false,
        )
    }

    /**
     * 跳转门控：登录检查已出结果，且（减动效 或 已展示满 [TOTAL_MS]）才可跳转。
     * 检查未出结果时无论动画是否播完都不跳转（停终帧等待）。
     */
    fun shouldNavigate(elapsedMs: Long, loginResolved: Boolean, reduceMotion: Boolean): Boolean =
        loginResolved && (reduceMotion || elapsedMs >= TOTAL_MS)

    /** 还需等待的最短展示时长（ms）；减动效恒为 0，已满 [TOTAL_MS] 为 0。 */
    fun remainingWaitMs(elapsedMs: Long, reduceMotion: Boolean): Long =
        if (reduceMotion) 0L else (TOTAL_MS - elapsedMs).coerceAtLeast(0L)

    /** 线性段进度：[startMs] 前为 0，[endMs] 后为 1，段内线性。 */
    private fun segment(elapsedMs: Long, startMs: Long, endMs: Long): Float =
        ((elapsedMs - startMs).toFloat() / (endMs - startMs).toFloat()).coerceIn(0f, 1f)

    private fun easeOutCubic(p: Float): Float {
        val q = 1f - p
        return 1f - q * q * q
    }

    private fun easeOutQuad(p: Float): Float {
        val q = 1f - p
        return 1f - q * q
    }

    /** easeOutBack（c1 = 1.70158）：0 → 过冲约 1.10 → 1；p = 0 时恰为 0。 */
    private fun easeOutBack(p: Float): Float {
        if (p <= 0f) return 0f
        if (p >= 1f) return 1f
        val c1 = 1.70158f
        val c3 = c1 + 1f
        val q = p - 1f
        return 1f + c3 * q * q * q + c1 * q * q
    }
}
