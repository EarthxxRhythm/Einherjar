package com.fittracker.app.ui.components

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtMotion

/**
 * 共享控件组（设计系统 v2 §7）：开关 / 步进器 / 列表行 / 输入框。
 * 与鸿蒙 `components/Controls.ets` 同构同值。页面只准用这些，不再手写。
 */

/** 开关：透镜旋钮弹簧滑动（分段同语汇），按下旋钮微胀。46×28，旋钮 22。 */
@Composable
fun FtSwitch(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    contentDescription: String? = null,
    enabled: Boolean = true,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val trackColor by animateColorAsState(
        targetValue = if (checked) FtColor.accent else Color.White.copy(alpha = 0.12f),
        animationSpec = tween(FtMotion.DURATION_PRESS, easing = FtMotion.EASE_MOTION),
        label = "ft-switch-track",
    )
    val knobX by animateDpAsState(
        targetValue = if (checked) 20.dp else 2.dp,
        animationSpec = spring(FtMotion.SEG_SLIDE_SPRING_DAMPING, FtMotion.SEG_SLIDE_SPRING_STIFFNESS),
        label = "ft-switch-knob",
    )
    Box(
        modifier = modifier
            .size(width = 46.dp, height = 28.dp)
            .clip(RoundedCornerShape(999.dp))
            .background(trackColor)
            .semantics {
                role = Role.Switch
                if (contentDescription != null) {
                    this.contentDescription = contentDescription
                }
            }
            .clickable(
                interactionSource = interaction,
                indication = null,
                enabled = enabled,
                onClick = { onCheckedChange(!checked) },
            ),
    ) {
        Box(
            modifier = Modifier
                .offset(x = knobX, y = 2.dp)
                .size(22.dp)
                .graphicsLayer {
                    val s = if (pressed && enabled) 1.12f else 1f
                    scaleX = s
                    scaleY = s
                }
                .clip(CircleShape)
                .background(if (checked) FtColor.onAccent else Color.White),
        )
    }
}

/**
 * 步进器：训练输入语汇——内收按压、大触控（44），不膨胀。
 * 减 / 数值 / 加，数值区等宽居中防跳动。
 */
@Composable
fun FtStepper(
    valueLabel: String,
    onMinus: () -> Unit,
    onPlus: () -> Unit,
    modifier: Modifier = Modifier,
    minusEnabled: Boolean = true,
    plusEnabled: Boolean = true,
    minusDescription: String? = null,
    plusDescription: String? = null,
    valueFontSize: Float = 15f,
    expandValue: Boolean = false,
) {
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(999.dp))
            .background(FtColor.levelBlock)
            .padding(3.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StepperKey("−", minusEnabled, minusDescription, onMinus)
        Text(
            text = valueLabel,
            color = FtColor.txtHi,
            fontSize = valueFontSize.sp,
            fontWeight = FontWeight(600),
            textAlign = TextAlign.Center,
            modifier = if (expandValue) {
                Modifier.weight(1f)
            } else {
                Modifier.widthIn(min = 56.dp)
            },
        )
        StepperKey("+", plusEnabled, plusDescription, onPlus)
    }
}

@Composable
private fun StepperKey(
    glyph: String,
    enabled: Boolean,
    description: String?,
    onClick: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    Box(
        modifier = Modifier
            .size(44.dp)
            .graphicsLayer {
                val s = if (pressed && enabled) FtMotion.PRESS_SCALE_ICON_BTN else 1f
                scaleX = s
                scaleY = s
            }
            .clip(CircleShape)
            .background(Color.White.copy(alpha = if (pressed && enabled) 0.16f else 0.10f))
            .semantics {
                role = Role.Button
                if (description != null) {
                    contentDescription = description
                }
            }
            .clickable(
                interactionSource = interaction,
                indication = null,
                enabled = enabled,
                onClick = onClick,
            ),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = glyph,
            color = if (enabled) FtColor.txtHi else FtColor.white40,
            fontSize = 20.sp,
            fontWeight = FontWeight(600),
        )
    }
}

/**
 * 列表行：标题/副标题 + 右侧值/尾部组件/箭头。行间发丝分隔由调用方
 * 在行间放 1dp divider 色块（只分行不勾轮廓，v2 §2）。
 */
@Composable
fun FtListRow(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    value: String? = null,
    showChevron: Boolean = false,
    onClick: (() -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    Row(
        modifier = modifier
            .fillMaxWidth()
            .defaultMinSize(minHeight = 52.dp)
            .background(
                if (pressed && onClick != null) {
                    Color.White.copy(alpha = 0.06f)
                } else {
                    Color.Transparent
                },
            )
            .then(
                if (onClick != null) {
                    Modifier.clickable(
                        interactionSource = interaction,
                        indication = null,
                        onClick = onClick,
                    )
                } else {
                    Modifier
                },
            )
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(text = title, color = FtColor.txtHi, fontSize = 15.sp)
            if (subtitle != null) {
                Text(text = subtitle, color = FtColor.white62, fontSize = 12.sp)
            }
        }
        if (value != null) {
            Text(text = value, color = FtColor.white62, fontSize = 13.sp)
        }
        if (trailing != null) {
            trailing()
        }
        if (showChevron) {
            Text(text = "›", color = FtColor.white40, fontSize = 20.sp)
        }
    }
}

/**
 * 输入框：块级面、无结构描边（v2 §2）；错误态才出现状态色描边。
 * 获焦由光标与面色阶表达，不加外圈（键盘场景外圈是噪音）。
 */
@Composable
fun FtTextField(
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    keyboardType: KeyboardType = KeyboardType.Text,
    isError: Boolean = false,
    singleLine: Boolean = true,
) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .defaultMinSize(minHeight = 48.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(FtColor.levelBlock)
            .then(
                if (isError) {
                    Modifier.border(1.dp, FtColor.accent, RoundedCornerShape(16.dp))
                } else {
                    Modifier
                },
            )
            .padding(horizontal = 16.dp, vertical = 12.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        if (value.isEmpty() && placeholder.isNotEmpty()) {
            Text(text = placeholder, color = FtColor.white40, fontSize = 15.sp)
        }
        BasicTextField(
            value = value,
            onValueChange = onValueChange,
            singleLine = singleLine,
            keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
            textStyle = TextStyle(color = FtColor.txtHi, fontSize = 15.sp),
            cursorBrush = SolidColor(FtColor.accent),
            modifier = Modifier.fillMaxWidth(),
        )
    }
}
