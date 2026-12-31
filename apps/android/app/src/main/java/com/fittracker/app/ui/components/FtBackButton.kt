package com.fittracker.app.ui.components

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.fittracker.app.R
import com.fittracker.app.ui.theme.FtMotion

/**
 * 统一顶栏返回按钮（双端同值，与鸿蒙侧同构组件对齐）。
 *
 * 规格（2026-12-29 X 式左箭头，用户反馈太大了同日缩小）：无底、无边、
 * 无容器，只有一枚左箭头 ←。箭头长 17dp（点位相对 44 触控盒中心：
 * 杆 (+8.5, 0) → 尖 (-8.5, 0)，箭头头 (-2.4, -6.1) → (-8.5, 0) →
 * (-2.4, +6.1)），描边 2.0dp 圆头圆角，纯白。彩色封面上靠柔投影保对比：
 * 同字形下移 1dp 先画三层黑色描边衰减（线宽 4.6/3.3/2.0、黑 12%/18%/35%）；
 * 深色页上黑投影融进底色、不可见，故双背景共用同一画法、不做场景分支。
 * 鸿蒙侧同参数 Canvas 重绘。
 * 触控盒 44×44 不变；按下内收 [FtMotion.PRESS_SCALE_ICON_BTN]（0.94），
 * [FtMotion.DURATION_PRESS]（120ms）。读屏名默认统一「返回」
 * （`common_a11y_back`），[Role.Button]。
 *
 * 只承载「返回」语义：关闭（×）、收起（chevron-down）等异语义按钮不走这里。
 */
@Composable
fun FtBackButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    contentDescription: String? = null,
) {
    val description = contentDescription ?: stringResource(R.string.common_a11y_back)
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) FtMotion.PRESS_SCALE_ICON_BTN else 1f,
        animationSpec = tween(FtMotion.DURATION_PRESS, easing = FtMotion.EASE_MOTION),
        label = "ft-back-press-scale",
    )
    Box(
        modifier = modifier
            .size(44.dp)
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .semantics {
                role = Role.Button
                this.contentDescription = description
            }
            .clickable(
                interactionSource = interaction,
                indication = null,
                onClick = onClick,
            ),
    ) {
        Canvas(modifier = Modifier.size(44.dp)) {
            val cx = size.width / 2f
            val cy = size.height / 2f
            val halfLen = 8.5.dp.toPx()
            val head = 6.1.dp.toPx()
            fun arrowPath(dy: Float): Path = Path().apply {
                moveTo(cx + halfLen, cy + dy)
                lineTo(cx - halfLen, cy + dy)
                lineTo(cx - halfLen + head, cy - head + dy)
                moveTo(cx - halfLen, cy + dy)
                lineTo(cx - halfLen + head, cy + head + dy)
            }
            // 柔投影（封面保对比）：下移 1dp、三层黑描边衰减近似模糊。
            val shadowDy = 1.dp.toPx()
            drawPath(
                path = arrowPath(shadowDy),
                color = Color.Black.copy(alpha = 0.12f),
                style = Stroke(4.6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
            )
            drawPath(
                path = arrowPath(shadowDy),
                color = Color.Black.copy(alpha = 0.18f),
                style = Stroke(3.3.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
            )
            drawPath(
                path = arrowPath(shadowDy),
                color = Color.Black.copy(alpha = 0.35f),
                style = Stroke(2.0.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
            )
            drawPath(
                path = arrowPath(0f),
                color = Color.White,
                style = Stroke(2.0.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
            )
        }
    }
}
