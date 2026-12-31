package com.fittracker.app.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.fittracker.app.ui.theme.FtColor

/**
 * 共享反馈组（设计系统 v2 §7）：空态 / 加载 / Toast。
 * 与鸿蒙 `components/Feedback.ets` 同构同值。
 * Toast 此前至少三页各写一份（设置/动作库/训练偏好），统一到这里。
 */

/** 空态：居中标题 + 说明 + 可选行动按钮。不放插图占位，文字承担信息。 */
@Composable
fun FtEmptyState(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 32.dp, vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = title,
            color = FtColor.txtHi,
            fontSize = 16.sp,
            fontWeight = FontWeight(600),
            textAlign = TextAlign.Center,
        )
        if (subtitle != null) {
            Text(
                text = subtitle,
                color = FtColor.white62,
                fontSize = 13.sp,
                textAlign = TextAlign.Center,
            )
        }
        if (actionLabel != null && onAction != null) {
            FtButton(
                text = actionLabel,
                onClick = onAction,
                variant = FtButtonVariant.Secondary,
                height = 44.dp,
                modifier = Modifier.padding(top = 8.dp),
            )
        }
    }
}

/** 加载态：accent 细环 + 可选标签。骨架屏不在 v2 范围（深色下噪音大于收益）。 */
@Composable
fun FtLoading(
    modifier: Modifier = Modifier,
    label: String? = null,
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        CircularProgressIndicator(
            color = FtColor.accent,
            trackColor = Color.White.copy(alpha = 0.10f),
            strokeWidth = 3.dp,
            modifier = Modifier.size(28.dp),
        )
        if (label != null) {
            Text(text = label, color = FtColor.white62, fontSize = 13.sp)
        }
    }
}

/**
 * Toast：底部居中胶囊，浮层级面（levelFloating）+ 柔阴影由面色阶承担，
 * 180ms fade + 上移 10。message 为 null 时退出；计时由调用方状态机管
 * （各页已有的 seq 状态机保持不变，只换渲染）。
 */
@Composable
fun FtToast(
    message: String?,
    modifier: Modifier = Modifier,
) {
    var shown by remember { mutableStateOf("") }
    if (message != null && message != shown) {
        shown = message
    }
    val slideOffset = with(LocalDensity.current) { 10.dp.roundToPx() }
    AnimatedVisibility(
        visible = message != null,
        modifier = modifier,
        enter = fadeIn(tween(180)) + slideInVertically(tween(180)) { slideOffset },
        exit = fadeOut(tween(180)) + slideOutVertically(tween(180)) { slideOffset },
    ) {
        Box(
            modifier = Modifier
                .widthIn(max = 320.dp)
                .clip(RoundedCornerShape(999.dp))
                .background(FtColor.levelFloating.copy(alpha = 0.94f))
                .padding(horizontal = 16.dp, vertical = 10.dp),
        ) {
            Text(
                text = shown,
                color = FtColor.txtHi,
                fontSize = 13.sp,
                textAlign = TextAlign.Center,
            )
        }
    }
}
