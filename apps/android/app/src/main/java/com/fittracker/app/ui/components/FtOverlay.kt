package com.fittracker.app.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtMotion
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/**
 * 共享浮层组（设计系统 v2 §7）：Sheet 容器 / 菜单。
 * 与鸿蒙 `components/Overlay.ets` 同构同值。
 */

/**
 * Sheet 容器：两档吸附（56%/90%，内容矮则单档，几何走 [FtSheetGeometry]）。
 * 抓手拖动跟手、松手速度投影选档或关闭、遮罩同步变透、上拉橡皮筋。
 * [contentHeightFraction] 给内容自然高占视图比，决定单/双档。
 */
@Composable
fun FtSheet(
    visible: Boolean,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
    contentHeightFraction: Float = 0.9f,
    content: @Composable () -> Unit,
) {
    if (!visible) {
        return
    }
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    BoxWithConstraints(modifier = modifier.fillMaxSize()) {
        val viewHeightDp = maxHeight.value
        val detents = FtSheetGeometry.detents(
            viewHeightDp,
            viewHeightDp * contentHeightFraction,
        )
        var heightDp by remember(detents) { mutableFloatStateOf(detents.firstOrNull() ?: 0f) }
        val animatedHeight = remember { Animatable(0f) }
        LaunchedEffect(detents) {
            animatedHeight.animateTo(
                detents.firstOrNull() ?: 0f,
                spring(FtMotion.SHEET_SPRING_DAMPING, FtMotion.SHEET_SPRING_STIFFNESS),
            )
        }
        val shownHeight = if (heightDp > 0f && animatedHeight.value == 0f) {
            heightDp
        } else {
            animatedHeight.value
        }
        val velocityTracker = remember { VelocityTracker() }

        // 遮罩
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(
                    Color.Black.copy(
                        alpha = 0.4f * FtSheetGeometry.scrimFraction(shownHeight, detents),
                    ),
                )
                .clickableNoRipple(onClick = onDismiss),
        )

        Column(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .height(shownHeight.dp)
                .clip(RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp))
                .background(FtColor.levelFloating)
                .padding(horizontal = 20.dp),
        ) {
            // 抓手：拖动区 28 高
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(28.dp)
                    .pointerInput(detents) {
                        detectVerticalDragGestures(
                            onDragStart = { velocityTracker.resetTracking() },
                            onDragEnd = {
                                val velocityDp = with(density) {
                                    velocityTracker.calculateVelocity().y.toDp().value
                                }
                                val target = FtSheetGeometry.resolveDetent(
                                    shownHeight, velocityDp, detents,
                                )
                                scope.launch {
                                    if (target < 0) {
                                        animatedHeight.animateTo(
                                            0f,
                                            spring(
                                                FtMotion.SHEET_SPRING_DAMPING,
                                                FtMotion.SHEET_SPRING_STIFFNESS,
                                            ),
                                        )
                                        onDismiss()
                                    } else {
                                        animatedHeight.animateTo(
                                            detents[target],
                                            spring(
                                                FtMotion.SHEET_SPRING_DAMPING,
                                                FtMotion.SHEET_SPRING_STIFFNESS,
                                            ),
                                        )
                                        heightDp = detents[target]
                                    }
                                }
                            },
                            onDragCancel = { },
                        ) { change, dragAmount ->
                            change.consume()
                            velocityTracker.addPosition(change.uptimeMillis, change.position)
                            val dragDp = with(density) { dragAmount.toDp().value }
                            val next = FtSheetGeometry.clampHeight(
                                animatedHeight.value - dragDp, detents,
                            )
                            scope.launch { animatedHeight.snapTo(next) }
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    modifier = Modifier
                        .size(width = 40.dp, height = 4.dp)
                        .clip(RoundedCornerShape(2.dp))
                        .background(Color.White.copy(alpha = 0.20f)),
                )
            }
            content()
        }
    }
}

/**
 * 菜单：从触发控件方向形变展开（scale 以右上为原点 + fade，popup 弹簧），
 * 关闭更快（close 弹簧）。调用方负责锚定位置（放在触发控件的 Box 里对齐）。
 */
@Composable
fun FtMenu(
    expanded: Boolean,
    onDismiss: () -> Unit,
    items: List<String>,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    AnimatedVisibility(
        visible = expanded,
        modifier = modifier,
        enter = fadeIn(tween(120)) + scaleIn(
            animationSpec = spring(
                FtMotion.POPUP_OPEN_SPRING_DAMPING,
                FtMotion.POPUP_OPEN_SPRING_STIFFNESS,
            ),
            initialScale = 0.85f,
            transformOrigin = TransformOrigin(1f, 0f),
        ),
        exit = fadeOut(tween(100)) + scaleOut(
            animationSpec = spring(
                FtMotion.POPUP_CLOSE_SPRING_DAMPING,
                FtMotion.POPUP_CLOSE_SPRING_STIFFNESS,
            ),
            targetScale = 0.9f,
            transformOrigin = TransformOrigin(1f, 0f),
        ),
    ) {
        Column(
            modifier = Modifier
                .widthIn(min = 180.dp, max = 260.dp)
                .clip(RoundedCornerShape(20.dp))
                .background(FtColor.levelFloating)
                .padding(vertical = 6.dp),
        ) {
            items.forEachIndexed { index, item ->
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickableNoRipple {
                            onSelect(index)
                            onDismiss()
                        }
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                ) {
                    Text(text = item, color = FtColor.txtHi, fontSize = 15.sp)
                }
            }
        }
    }
}
