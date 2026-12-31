package com.fittracker.app.ui.screens.plangroup

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

/**
 * F 大图封面（计划组详情 + 列表封面条共用）。
 *
 * 色彩公式（F-deep-spec 决策 2）：`mix(coverColor, #0F0F0F, t)`，
 * 渐变 top .68 / mid .80 / bot .88，杠铃片环 .72 / .72 / .50（外→内，
 * 与出图脚本 `draw_F_deep_v2.py` 的 ring2/ring2/ring 一致），四套同公式无手调。
 * 无数字水印、无 chips——辨识靠色相 + 标题。
 */

/** 封面渐变三色（top / mid / bot）。 */
internal data class FtCoverColors(val top: Color, val mid: Color, val bot: Color)

/**
 * `mix(cover, #0F0F0F, t)`：每通道 `round(v * (1 - t) + 15 * t)`。
 *
 * [coverColor] 为 `#RRGGBB`（`PresetPlan.coverColor`）；解析失败回退中性深灰，
 * 不让坏数据把封面画成亮色块。
 */
internal fun mixCoverColor(coverColor: String, t: Float): Color {
    val hex = coverColor.trim().removePrefix("#")
    val rgb = hex.toLongOrNull(16)
    if (hex.length != 6 || rgb == null) return Color(0xFF1F1F1F)
    fun channel(shift: Int): Int {
        val v = ((rgb shr shift) and 0xFF).toInt()
        return (v * (1f - t) + 15f * t).roundToInt().coerceIn(0, 255)
    }
    return Color(
        red = channel(16),
        green = channel(8),
        blue = channel(0),
    )
}

/** 封面渐变色：top .68 / mid .80 / bot .88。 */
internal fun coverColors(coverColor: String): FtCoverColors = FtCoverColors(
    top = mixCoverColor(coverColor, 0.68f),
    mid = mixCoverColor(coverColor, 0.80f),
    bot = mixCoverColor(coverColor, 0.88f),
)

/** 屏高 → 封面高：≤640 时 200，≤700 时 232，其余 292（小高度降级）。 */
internal fun coverHeightForScreen(screenHeightDp: Float): Float = when {
    screenHeightDp <= 640f -> 200f
    screenHeightDp <= 700f -> 232f
    else -> 292f
}

/**
 * 封面绘制：纵向渐变 + 右上杠铃片（环 r86/64/44、线宽 9、中心点 r13，
 * 圆心距右 [plateCenterFromRight]、距顶 [plateCenterY]，整体 [plateScale] 缩放）。
 *
 * 列表封面条用 scale 0.42 / 圆心距右 56 / 距顶 40；详情用 scale 1 / 距右 96 / 距顶 104。
 * [plateAlpha] 供滚动收起时杠铃片淡出。
 */
@Composable
internal fun PlanCover(
    coverColor: String,
    modifier: Modifier = Modifier,
    plateScale: Float = 1f,
    plateCenterFromRight: Dp = 96.dp,
    plateCenterY: Dp = 104.dp,
    plateAlpha: Float = 1f,
    content: @Composable () -> Unit = {},
) {
    val colors = coverColors(coverColor)
    val ringOuter = mixCoverColor(coverColor, 0.72f)
    val ringInner = mixCoverColor(coverColor, 0.50f)
    Box(modifier = modifier) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            drawRect(
                brush = Brush.verticalGradient(
                    colors = listOf(colors.top, colors.mid, colors.bot),
                ),
            )
            if (plateAlpha > 0f) {
                val center = Offset(
                    x = size.width - plateCenterFromRight.toPx(),
                    y = plateCenterY.toPx(),
                )
                val strokeWidth = 9.dp.toPx() * plateScale
                listOf(86f to ringOuter, 64f to ringOuter, 44f to ringInner)
                    .forEach { (radius, color) ->
                        drawCircle(
                            color = color.copy(alpha = plateAlpha),
                            radius = radius.dp.toPx() * plateScale,
                            center = center,
                            style = Stroke(width = strokeWidth),
                        )
                    }
                drawCircle(
                    color = ringInner.copy(alpha = plateAlpha),
                    radius = 13.dp.toPx() * plateScale,
                    center = center,
                )
            }
        }
        content()
    }
}
