package com.fittracker.app.ui.components

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtMotion
import com.fittracker.app.ui.theme.FtShape
import com.fittracker.app.ui.theme.FtSpace

/**
 * 按钮三级语义（见 `docs/ui/buttons.md`）。
 */
enum class FtButtonVariant {
    /** 主操作：实心强调色，深色文字 */
    Primary,

    /** 次操作：次级面 + 描边 */
    Secondary,

    /** 低优先：透明底，次要文字 */
    Ghost,
}

/**
 * FitTracker 按钮（平面按压 2026-12-05 起；按下膨胀 2026-12-26 v2 试点）。
 *
 * 规格见 `docs/ui/buttons.md` + `docs/ui/design-system-v2.md`，与 Harmony
 * 侧 `AppButton.ets` / `ButtonPress.ets` 同构：
 *   主操作：常态 #50ECA7 面 / #07100B 字；按下 #45C9A1 面 + 膨胀；
 *   次操作：无描边 10% 白面；按下 16% 白面 + 膨胀；
 *   文字：  常态 62% 白字；按下 92% 白字（不缩放）。
 * 膨胀为各向异性：纵向 scale = min(1.25, 1 + 6/height)，横向只取增量的
 * 1/4——全宽按钮横向等比膨胀会溢出屏幕，纵向膨胀才是「抬起」感的来源。
 * 缩放走膨胀弹簧（k=311, ζ=0.59），色阶仍 120ms。
 *
 * **为什么废弃厚底**：旧方案用 `drawBehind` 画 4dp 底边 + `padding(bottom = depth)`
 * 让内容避让，等价 CSS `border-bottom: 4px solid`。厚底要在每个手写 CTA 里各写一份，
 * 全仓 15 处副本，漏改一处就会同屏出现两种按钮语汇；4dp 硬边在 40dp 高的小按钮上
 * 还会挤压文字行高。平面色阶 + 1% 内收在小尺寸下同样可读。
 */
@Composable
fun FtButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    variant: FtButtonVariant = FtButtonVariant.Primary,
    enabled: Boolean = true,
    fontSize: Float = 15f,
    fontWeight: Int = 600,
    height: Dp = 52.dp,
    shape: RoundedCornerShape = FtShape.md,
    leading: (@Composable () -> Unit)? = null,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val active = enabled && pressed
    var focused by remember { mutableStateOf(false) }

    // 按下膨胀（v2）：主/次按钮纵向膨胀、横向微胀，弹簧驱动可打断；
    // 文字按钮只变色阶。公式与鸿蒙 ButtonPress.swellScaleY 同构。
    val swellY = if (variant != FtButtonVariant.Ghost && active) {
        minOf(FtMotion.SWELL_MAX_SCALE, 1f + 6f / height.value)
    } else {
        1f
    }
    val scaleY by animateFloatAsState(
        targetValue = swellY,
        animationSpec = spring(FtMotion.SWELL_SPRING_DAMPING, FtMotion.SWELL_SPRING_STIFFNESS),
        label = "ft-button-swell-y",
    )
    val scaleX by animateFloatAsState(
        targetValue = 1f + (swellY - 1f) * 0.25f,
        animationSpec = spring(FtMotion.SWELL_SPRING_DAMPING, FtMotion.SWELL_SPRING_STIFFNESS),
        label = "ft-button-swell-x",
    )

    val bgTarget: Color = when (variant) {
        FtButtonVariant.Primary -> if (active) FtColor.accentDeep else FtColor.accent
        FtButtonVariant.Secondary -> when {
            !enabled -> FtColor.buttonSecondaryDisabled
            active -> FtColor.buttonSecondaryPressed
            else -> FtColor.buttonSecondary
        }
        FtButtonVariant.Ghost -> Color.Transparent
    }
    val bg by animateColorAsState(
        targetValue = bgTarget,
        animationSpec = tween(FtMotion.DURATION_PRESS, easing = FtMotion.EASE_MOTION),
        label = "ft-button-press-bg",
    )
    val fgTarget: Color = when (variant) {
        FtButtonVariant.Primary -> FtColor.onAccent
        FtButtonVariant.Secondary -> FtColor.txtHi
        FtButtonVariant.Ghost -> if (active) FtColor.white92 else FtColor.white62
    }
    val fg by animateColorAsState(
        targetValue = fgTarget,
        animationSpec = tween(FtMotion.DURATION_PRESS, easing = FtMotion.EASE_MOTION),
        label = "ft-button-press-fg",
    )

    Box(
        modifier = modifier
            .graphicsLayer {
                this.scaleX = scaleX
                this.scaleY = scaleY
            }
            .defaultMinSize(minHeight = height)
            // 获焦外圈：画在 clip 之前，才不会裁掉 2dp 外扩部分（键盘/TV 生效）。
            .drawBehind {
                if (!focused || !enabled) return@drawBehind
                val stroke = 2.dp.toPx()
                val corner = shape.topStart.toPx(Size(size.width, size.height), this)
                drawRoundRect(
                    color = FtColor.buttonFocusRing,
                    topLeft = Offset(-stroke, -stroke),
                    size = Size(size.width + stroke * 2, size.height + stroke * 2),
                    cornerRadius = CornerRadius(corner + stroke),
                    style = Stroke(stroke),
                )
            }
            .clip(shape)
            .background(bg)
            .then(
                if (variant == FtButtonVariant.Secondary) {
                    val strokeColor = when {
                        !enabled -> FtColor.buttonSecondaryBorderDisabled
                        focused -> FtColor.buttonFocusBorder
                        else -> FtColor.buttonSecondaryBorder
                    }
                    Modifier.border(BorderStroke(1.dp, strokeColor), shape)
                } else {
                    Modifier
                },
            )
            .focusable(enabled)
            .onFocusChanged { focused = it.isFocused }
            .clickable(
                interactionSource = interaction,
                indication = null,
                enabled = enabled,
                onClick = onClick,
            ),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(FtSpace.s),
            modifier = Modifier.padding(horizontal = FtSpace.xxl),
        ) {
            if (leading != null) {
                leading()
            }
            Text(
                text = text,
                color = if (enabled) fg else FtColor.white32,
                fontSize = fontSize.sp,
                fontWeight = FontWeight(fontWeight),
            )
        }
    }
}
