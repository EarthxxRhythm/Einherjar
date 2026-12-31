@file:OptIn(ExperimentalSharedTransitionApi::class)
package com.fittracker.app.ui.screens.library

import androidx.activity.compose.BackHandler
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionScope
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.fittracker.app.R
import com.fittracker.app.data.service.ContentRepository
import com.fittracker.app.ui.components.clickableNoRipple
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtMotion
import com.fittracker.app.ui.theme.FtShape
import com.fittracker.app.ui.theme.FtType

/**
 * 动作详情弹层（共享组件）：动作库卡片与计划详情动作行共用同一份内容与语汇，
 * 取代已删除的旧动作详情全页（`exerciseDetail` 路由）。
 *
 * 版式源：原型 `.lib-sheet` L354-469（遮罩 + 居中卡片，`max-height: 84%`），
 * 原实现为 `LibraryScreen` 内私有 `DetailSheet`，本文件为其逐字迁移 + 两处语境适配：
 * - [sharedScope] 非空（动作库）：面板与卡片共享元素转场，打开放大、关闭缩回；
 *   为空（计划详情）：无卡片可共享，改走遮罩淡入 + 面板淡入上移（同一
 *   `DURATION_OVERLAY` / `EASE_MOTION` 口径）。
 * - [onAddToPlan] 非空（动作库）才渲染「加入训练计划」CTA；计划详情已在计划内，
 *   传 null 不渲染，避免重复/假加入。
 *
 * 系统返回先关弹层（[BackHandler]，`visible` 时启用），不退屏；遮罩点击与关闭钮同走
 * [onClose]。关闭后调用方须保留组件至转场结束再移出组件树（动作库与计划详情均
 * 延迟 400ms 清空，≥ `DURATION_OVERLAY` 220ms），否则淡出/缩回被硬切。
 *
 * 无演示媒体的动作走 [ExerciseGif] 的同尺寸占位块（诚实空态，不伪造媒体）。
 */
@Composable
fun ExerciseDetailSheet(
    exercise: FtLibraryExercise,
    visible: Boolean,
    onClose: () -> Unit,
    addedToPlan: Boolean = false,
    onAddToPlan: (() -> Unit)? = null,
    sharedScope: SharedTransitionScope? = null,
) {
    BackHandler(enabled = visible, onBack = onClose)

    // 入场进度：挂载首帧先落 0、下一帧翻 true 再动画到 1——调用方在同一帧
    // 同时置数据与 visible=true，若直接以 visible 为目标，animateFloatAsState
    // 初值即终值，入场动画不会发生。关闭（visible=false）反向到 0。
    var entered by remember { mutableStateOf(false) }
    LaunchedEffect(visible) {
        if (visible) entered = true
    }
    // 遮罩透明度随面板显隐过渡：鸿蒙端 backdrop 用 `TransitionEffect.OPACITY`
    // + `DURATION_OVERLAY`（ExerciseLibraryPage.ets:537）；无共享元素时同一进度
    // 同时驱动面板淡入上移。
    val progress by animateFloatAsState(
        targetValue = if (visible && entered) 1f else 0f,
        animationSpec = tween(FtMotion.DURATION_OVERLAY, easing = FtMotion.EASE_MOTION),
        label = "exercise-sheet-progress",
    )

    // 难度展示：内容库给语言无关 token，展示名走资源（未知 token 回落原文）
    val levelText = FtLibraryModel.difficultyLabelRes(exercise.level)
        ?.let { stringResource(it) }
        ?: exercise.level
    val sheetDesc = stringResource(R.string.library_a11y_sheet) // 原型 `aria-label`（L607）
    val closeDesc = stringResource(R.string.library_a11y_close) // 原型 aria-label（L614）
    BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
        val maxSheetHeight = maxHeight * 0.84f // `.lib-sheet-card { max-height: 84% }`
        val shape = RoundedCornerShape(26.dp)


        // `.lib-sheet-backdrop { background: rgba(4,7,9,.55) }`
        Box(
            modifier = Modifier
                .fillMaxSize()
                // 按基色 alpha（0x8C ≈ .55）等比缩放，保持原型色值与淡出同步
                .background(SheetBackdrop.copy(alpha = SheetBackdrop.alpha * progress))
                .semantics { contentDescription = sheetDesc }
                .clickableNoRipple(onClick = onClose),
        )

        Box(
            modifier = Modifier
                .align(Alignment.Center) // 由贴底改为居中：共享元素的目标位置
                .fillMaxWidth()
                .heightIn(max = maxSheetHeight)
                // 与卡片同一 key；视觉修饰须在其后，才会被带入共享渲染。
                // 无共享作用域（计划详情行点击）时改走 progress 的淡入 + 上移入场。
                .then(
                    if (sharedScope != null) {
                        with(sharedScope) {
                            Modifier.sharedElementWithCallerManagedVisibility(
                                rememberSharedContentState(key = "lib-card-" + exercise.id),
                                visible = visible,
                            )
                        }
                    } else {
                        Modifier.graphicsLayer {
                            alpha = progress
                            translationY = (1f - progress) * 48.dp.toPx()
                        }
                    },
                )
                .clip(shape)
                .background(SheetFill) // #0E1316
                // 卡片吞掉点击，避免透传到遮罩（原型只在 backdrop 命中时关闭，L857-861）
                .clickableNoRipple(onClick = {}),
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState()) // `overflow-y: auto`
                    .padding(start = 18.dp, end = 18.dp, top = 12.dp, bottom = 20.dp), // `padding: 12px 18px 20px`
            ) {
                // 演示框画幅按姿势自适应（ExerciseDemoAspect：站立 3:4 / 坐姿 1:1 /
                // 躺卧 16:9），高度上限 440dp 防竖屏档把弹层撑满；框宽由上限反推、
                // 水平居中。素材同档生产，Fit 不裁切。
                val demoAspect = ExerciseDemoAspect.aspectFor(exercise.id)
                BoxWithConstraints(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(bottom = 16.dp),
                ) {
                    val frameWidth = minOf(maxWidth, 440.dp * demoAspect)
                    Box(
                        modifier = Modifier
                            .align(Alignment.Center)
                            .size(frameWidth, frameWidth / demoAspect),
                    ) {
                        ExerciseGif(
                            gifAsset = FtLibraryModel.gifAssetFor(exercise),
                            iconSize = 36.dp,
                            fill = SheetMediaFill,
                            contentDescription = stringResource(R.string.library_a11y_demo_gif, exercise.name),
                            contentScale = ContentScale.Fit,
                        )
                        Box(
                            modifier = Modifier
                                .align(Alignment.TopStart)
                                .padding(start = 10.dp, top = 10.dp)
                                .clip(FtShape.pill)
                                .background(SheetMediaTagFill) // rgba(7,10,12,.62)
                                .padding(horizontal = 9.dp, vertical = 4.dp),
                        ) {
                            Text(
                                text = stringResource(FtLibraryModel.SHEET_MEDIA_TAG_RES),
                                style = FtType.natural(11f, 600),
                                color = FtColor.txtHi,
                                maxLines = 1,
                            )
                        }
                    }
                }

                // `.lib-sheet-head`：标题 + 关闭
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.Top, // `align-items: flex-start`
                    horizontalArrangement = Arrangement.spacedBy(12.dp), // `gap: 12px`
                ) {
                    Text(
                        text = exercise.name,
                        modifier = Modifier.weight(1f),
                        style = FtType.natural(21f, 700).copy(lineHeight = 25.2.sp), // 1.2 × 21px
                        color = FtColor.txtHi,
                    )
                    Box(
                        modifier = Modifier
                            .size(36.dp)
                            .clip(FtShape.pill)
                            .background(SheetCloseFill) // rgba(255,255,255,.06)
                            .semantics { contentDescription = closeDesc }
                            .clickableNoRipple(onClick = onClose),
                        contentAlignment = Alignment.Center,
                    ) {
                        SheetCloseIcon(modifier = Modifier.size(18.dp), color = FtColor.white70)
                    }
                }

                // `.lib-sheet-tags`：部位 / 器械 / 难度（原型 L776 三枚同款标签）
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 12.dp), // `.lib-sheet-tags { margin-top: 12px }`
                        horizontalArrangement = Arrangement.spacedBy(7.dp), // `gap: 7px`
                ) {
                    listOf(exercise.part, exercise.equipment, levelText).forEach { tag ->
                        Box(
                            modifier = Modifier
                                .clip(FtShape.pill)
                                .background(FtColor.accent12) // rgba(80,236,167,.12)
                                .padding(horizontal = 11.dp, vertical = 4.dp),
                        ) {
                            Text(
                                text = tag,
                                style = FtType.natural(11.5f, 600),
                                color = FtColor.accent,
                                maxLines = 1,
                            )
                        }
                    }
                }

                // `.lib-sheet-rows`：三行键值（目标肌群 / 器械 / 难度）
                Column(modifier = Modifier.padding(top = 6.dp)) { // `.lib-sheet-rows { margin-top: 6px }`
                    SheetRow(
                        label = stringResource(FtLibraryModel.SHEET_ROW_LABEL_RES[0]),
                        value = exercise.muscles,
                    )
                    SheetRow(
                        label = stringResource(FtLibraryModel.SHEET_ROW_LABEL_RES[1]),
                        value = exercise.equipment,
                    )
                    SheetRow(
                        label = stringResource(FtLibraryModel.SHEET_ROW_LABEL_RES[2]),
                        value = levelText,
                    )
                }

                // `.lib-sheet-tip`：动作要点
                Text(
                    text = exercise.tip,
                    modifier = Modifier.padding(top = 14.dp), // `.lib-sheet-tip { margin-top: 14px }`
                    style = FtType.natural(13f).copy(lineHeight = 21.45.sp), // 1.65 × 13px
                    color = FtColor.white62,
                )

                // `.lib-sheet-cta`：52 高、圆角 16、翡翠底。
                // 仅动作库语境传入 [onAddToPlan]；计划详情已在计划内，不重复给「加入」。
                if (onAddToPlan != null) Box(
                    modifier = Modifier
                        .padding(top = 18.dp) // `margin-top: 18px`
                        .fillMaxWidth()
                        .height(52.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(FtColor.accent)
                        .clickableNoRipple(enabled = !addedToPlan, onClick = onAddToPlan),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = if (addedToPlan) {
                            stringResource(FtLibraryModel.SHEET_CTA_DONE_RES)
                        } else {
                            stringResource(FtLibraryModel.SHEET_CTA_RES)
                        },
                        style = FtType.natural(15f, 700).copy(letterSpacing = 0.15.sp), // .01em × 15px
                        color = FtColor.onAccent,
                    )
                }
            }
        }
    }
}

/**
 * 按内容库 [exerciseId] 打开动作详情弹层（计划详情动作行入口）。
 *
 * 解析走 [ContentRepository.getExercise] + [FtLibraryModel.toLibraryExercise]，
 * 与动作库卡片同一数据口径。id 解析不到（内容库未装载 / id 失效）时渲染诚实
 * 空态卡片（可关、系统返回先关），不静默无响应、也不伪造动作内容。
 */
@Composable
fun ExerciseDetailSheet(
    exerciseId: String,
    visible: Boolean,
    onClose: () -> Unit,
) {
    val exercise = remember(exerciseId) {
        ContentRepository.getExercise(exerciseId)?.let { FtLibraryModel.toLibraryExercise(it) }
    }
    if (exercise != null) {
        ExerciseDetailSheet(exercise = exercise, visible = visible, onClose = onClose)
    } else {
        ExerciseDetailSheetNotFound(visible = visible, onClose = onClose)
    }
}

/** [exerciseId] 解析不到时的空态：同遮罩/卡片语汇，只报未找到 + 关闭。 */
@Composable
private fun ExerciseDetailSheetNotFound(visible: Boolean, onClose: () -> Unit) {
    BackHandler(enabled = visible, onBack = onClose)
    var entered by remember { mutableStateOf(false) }
    LaunchedEffect(visible) {
        if (visible) entered = true
    }
    val progress by animateFloatAsState(
        targetValue = if (visible && entered) 1f else 0f,
        animationSpec = tween(FtMotion.DURATION_OVERLAY, easing = FtMotion.EASE_MOTION),
        label = "exercise-sheet-not-found-progress",
    )
    val sheetDesc = stringResource(R.string.library_a11y_sheet)
    val closeDesc = stringResource(R.string.library_a11y_close)
    Box(modifier = Modifier.fillMaxSize()) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(SheetBackdrop.copy(alpha = SheetBackdrop.alpha * progress))
                .semantics { contentDescription = sheetDesc }
                .clickableNoRipple(onClick = onClose),
        )
        Box(
            modifier = Modifier
                .align(Alignment.Center)
                .fillMaxWidth()
                .graphicsLayer {
                    alpha = progress
                    translationY = (1f - progress) * 48.dp.toPx()
                }
                .clip(RoundedCornerShape(26.dp))
                .background(SheetFill)
                .clickableNoRipple(onClick = {}),
        ) {
            Column(
                modifier = Modifier.padding(start = 18.dp, end = 18.dp, top = 12.dp, bottom = 20.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.Top,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Text(
                        text = stringResource(R.string.library_sheet_not_found),
                        modifier = Modifier.weight(1f),
                        style = FtType.natural(21f, 700).copy(lineHeight = 25.2.sp),
                        color = FtColor.txtHi,
                    )
                    Box(
                        modifier = Modifier
                            .size(36.dp)
                            .clip(FtShape.pill)
                            .background(SheetCloseFill)
                            .semantics { contentDescription = closeDesc }
                            .clickableNoRipple(onClick = onClose),
                        contentAlignment = Alignment.Center,
                    ) {
                        SheetCloseIcon(modifier = Modifier.size(18.dp), color = FtColor.white70)
                    }
                }
            }
        }
    }
}

/** `.lib-sheet-row` L449-451：键左值右、底部分隔线。 */
@Composable
private fun SheetRow(label: String, value: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .drawBehind {
                // `border-bottom: 1px solid var(--hairline)`：只画底边
                drawRect(
                    color = FtColor.hairline,
                    topLeft = Offset(0f, size.height - 1.dp.toPx()),
                    size = Size(size.width, 1.dp.toPx()),
                )
            }
            .padding(vertical = 13.dp), // `padding: 13px 0`
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp), // `gap: 16px`
    ) {
        Text(
            text = label,
            style = FtType.natural(13f),
            color = FtColor.white54,
            maxLines = 1,
        )
        Box(modifier = Modifier.weight(1f))
        Text(
            text = value,
            style = FtType.natural(13f, 600),
            color = FtColor.txtHi,
            textAlign = TextAlign.End,
            maxLines = 2,
        )
    }
}


// ── 弹层色值（随 DetailSheet 自 LibraryScreen 迁入，逐字不变） ──────

/** `.lib-sheet-backdrop` 底 `rgba(4,7,9,.55)` → round(140.25) = 140 = 0x8C */
private val SheetBackdrop = Color(0x8C040709)

/** `.lib-sheet-card` 底 `#0E1316` */
private val SheetFill = FtColor.levelFloating // v2 悬浮级面

/** `.lib-sheet-media` 底 `rgba(255,255,255,.045)` → round(11.475) = 11 = 0x0B */
private val SheetMediaFill = Color(0x0BFFFFFF)

/** `.lib-sheet-media-tag` 底 `rgba(7,10,12,.62)` → round(158.1) = 158 = 0x9E */
private val SheetMediaTagFill = Color(0x9E070A0C)

/** `.lib-sheet-close` 底 `rgba(255,255,255,.06)` → round(15.3) = 15 = 0x0F */
private val SheetCloseFill = Color(0x0FFFFFFF)

private const val SHEET_ICON_VIEW = 24f

/** 关闭（原型 `#i-close`，L520-522）：`M6 6l12 12M18 6 6 18`，描边 2。 */
@Composable
private fun SheetCloseIcon(modifier: Modifier = Modifier, color: Color = Color.Unspecified) {
    Canvas(modifier = modifier) {
        val k = size.minDimension / SHEET_ICON_VIEW
        val p = Path().apply {
            moveTo(6f * k, 6f * k); lineTo(18f * k, 18f * k)
            moveTo(18f * k, 6f * k); lineTo(6f * k, 18f * k)
        }
        drawPath(p, color, style = Stroke(2f * k, cap = StrokeCap.Round))
    }
}
