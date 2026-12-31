package com.fittracker.app.ui.components

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.unit.dp
import com.fittracker.app.ui.theme.FtColor

/**
 * 按钮获焦外圈（docs/ui/buttons.md §2 获焦列）。
 *
 * 键盘 / TV / 外接指针把焦点移到按钮时在按钮外侧画 2dp accent 30% 外圈；
 * 必须画在 `.clip(shape)` 之前，否则外扩的 2dp 会被裁掉。
 * 触屏不会触发焦点，因此对手机观感零影响。
 */
fun Modifier.buttonFocusRing(shape: Shape, focused: Boolean): Modifier = this.drawBehind {
    if (!focused) return@drawBehind
    val stroke = 2.dp.toPx()
    val corner = (shape as? RoundedCornerShape)?.topStart?.toPx(Size(size.width, size.height), this) ?: 0f
    drawRoundRect(
        color = FtColor.buttonFocusRing,
        topLeft = Offset(-stroke, -stroke),
        size = Size(size.width + stroke * 2, size.height + stroke * 2),
        cornerRadius = CornerRadius(corner + stroke),
        style = Stroke(stroke),
    )
}

/** 次操作按钮的 1dp 描边色：获焦 accent 60%，否则 22% 白。 */
fun secondaryButtonBorderColor(focused: Boolean): Color =
    if (focused) FtColor.buttonFocusBorder else FtColor.buttonSecondaryBorder

/** 次操作按钮的禁用描边色。 */
fun secondaryButtonBorderColorDisabled(): Color = FtColor.buttonSecondaryBorderDisabled
