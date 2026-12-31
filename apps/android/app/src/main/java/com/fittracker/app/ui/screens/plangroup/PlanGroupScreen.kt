package com.fittracker.app.ui.screens.plangroup

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import androidx.lifecycle.viewmodel.compose.viewModel
import com.fittracker.app.R
import com.fittracker.app.data.model.ExerciseContent
import com.fittracker.app.data.model.PresetPlan
import com.fittracker.app.data.model.TrainingDay
import com.fittracker.app.data.service.ContentRepository
import com.fittracker.app.data.service.TrainingPlanRepository
import com.fittracker.app.ui.components.FtBackButton
import com.fittracker.app.ui.components.clickableNoRipple
import com.fittracker.app.ui.screens.library.ExerciseDetailSheet
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtShape
import com.fittracker.app.ui.theme.FtType
import java.util.Calendar
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * 计划组详细页（F 大图封面 + E2 周历大格选择器，F-deep-spec）。
 *
 * 版式：封面高 292（屏高 ≤700 时 232、≤640 时 200），抽屉顶 268 圆角 28
 * 面 #171717；选择器在抽屉内（y284、高 80），列表标题紧随，动作行高 58；
 * CTA 高 52 固定底（底边距 32）。滚动时封面收起为 72 高标题条
 * （返回 + 计划名 19 bold + 已练次数右对齐，杠铃片淡出），选择器吸顶于
 * 标题条下（间距 12），列表标题吸顶块高 40 带底发丝线——换日不用回顶。
 *
 * 收起实现：嵌套滚动先消费上滑收起封面（collapse），再滚动动作列表；
 * 下滑先回滚列表、再展开封面。选择器/标题在滚动内容内以 scrollOffset
 * 反向偏移实现吸顶，x/宽不变无跳位。内容不足一屏时也能收起，
 * 不靠堆空白撑滚动距离。
 *
 * 数据/逻辑不变：启用走 [PlanGroupViewModel.usePlan]（enablePlan 落盘 +
 * 回读校验），排期只读模板，进度为已练次数（0 次不显示）。
 * 动作行可点性见 [PlanExerciseAlias]：整套计划全行可解析才开启箭头/按压，
 * 否则整表静态。
 */
@Composable
fun PlanGroupScreen(
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    planId: String = "",
    vm: PlanGroupViewModel = viewModel(),
) {
    val scope = rememberCoroutineScope()
    val plan: PresetPlan? = remember(planId) {
        if (planId.isEmpty()) null else TrainingPlanRepository.getPresetPlanById(planId)
    }
    // 内容库可能尚未预热完成：确保装载后重算动作解析（全行可点门槛依赖它）。
    val context = LocalContext.current
    var contentLoaded by remember { mutableStateOf(ContentRepository.isLoaded) }
    LaunchedEffect(Unit) {
        if (!contentLoaded) {
            runCatching { ContentRepository.ensureLoaded(context) }
            contentLoaded = true
        }
    }
    val detail: FtPlanGroupDetailView? = remember(plan, contentLoaded) {
        plan?.let { buildGroupDetail(it) }
    }
    // 动作详情弹层（与动作库共用 ExerciseDetailSheet）：行点击只记 exerciseId，
    // 不再跳旧动作详情全页。关闭后保留至转场结束再清空（同动作库口径，400ms
    // ≥ DURATION_OVERLAY 220ms），否则遮罩淡出/面板退场被硬切。
    var sheetExerciseId by remember { mutableStateOf<String?>(null) }
    var sheetVisible by remember { mutableStateOf(false) }
    LaunchedEffect(sheetVisible, sheetExerciseId) {
        if (sheetExerciseId != null && !sheetVisible) {
            delay(400)
            if (!sheetVisible) sheetExerciseId = null
        }
    }

    LaunchedEffect(planId) { vm.load(planId) }

    LaunchedEffect(vm.toast) {
        if (vm.toast != null) {
            delay(1800)
            vm.dismissToast()
        }
    }
    LaunchedEffect(vm.switchedTick) {
        if (vm.switchedTick > 0) {
            delay(900)
            onBack()
        }
    }

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(FtColor.levelPage),
    ) {
        if (plan == null || detail == null) {
            FtBackButton(
                onClick = onBack,
                modifier = Modifier.offset(x = 16.dp, y = 44.dp),
            )
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text(
                    text = stringResource(R.string.plangroup_not_found),
                    style = FtType.natural(14f),
                    color = FtColor.white54,
                )
            }
            return@Box
        }

        val cells = remember(plan) { buildPickerCells(plan) }
        val todayWeekday = remember {
            // Calendar: 周日=1…周六=7 → 周一=0…周日=6
            (Calendar.getInstance().get(Calendar.DAY_OF_WEEK) + 5) % 7
        }
        val defaultWeekday = remember(cells, todayWeekday) {
            defaultSelectedWeekday(cells, todayWeekday)
        }
        var selectedWeekday by remember(planId, defaultWeekday) {
            mutableIntStateOf(defaultWeekday)
        }
        var userSelected by remember(planId) { mutableStateOf(false) }
        val selectedCell = cells.getOrNull(selectedWeekday)
        val selectedDayIndex = selectedCell?.dayIndex ?: 0
        val selectedDay = detail.days.getOrNull(selectedDayIndex) ?: detail.days.first()
        val todayIsRest = cells.getOrNull(todayWeekday)?.isRest == true
        val headingIsNext = todayIsRest && !userSelected && selectedWeekday == defaultWeekday

        val trainedCount = vm.progress.totalSessions
        val planName = planDisplayName(plan.id, detail.name)
        val audience = planAudience(plan.id, detail.targetAudience)
        val metaText = if (trainedCount > 0) {
            audience + " · " + stringResource(R.string.plangroup_progress_count, trainedCount)
        } else {
            audience
        }
        val dayLabel = planDayLabel(plan.id, selectedDayIndex, selectedDay.title)
        val weekdayFull = stringResource(weekdayFullRes(selectedWeekday))
        val heading = if (headingIsNext) {
            stringResource(R.string.plangroup_heading_next, weekdayFull, dayLabel)
        } else {
            stringResource(R.string.plangroup_heading_day, weekdayFull, dayLabel)
        }
        val allClickable = remember(detail, contentLoaded) {
            PlanExerciseAlias.allResolvable(
                detail.days.flatMap { day -> day.exercises.map { it.name } },
                ContentRepository.exercises(),
            )
        }

        BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
            val screenHeightDp = maxHeight.value
            val coverHeight = coverHeightForScreen(screenHeightDp)
            val drawerTop = coverHeight - 24f
            val pickerTop = drawerTop + 16f
            val rowHeight = if (screenHeightDp <= 700f) 54f else 58f
            val density = LocalDensity.current
            val statusTopDp = with(density) {
                WindowInsets.statusBars.getTop(density).toDp().value
            }
            // 收起标题条内容高 72，另加状态栏高，避免返回钮压状态栏。
            val barHeight = 72f + statusTopDp
            val collapseDistance = (pickerTop - (barHeight + 12f)).coerceAtLeast(0f)
            val collapseDistancePx = with(density) { collapseDistance.dp.toPx() }

            val collapseState = remember(planId) { mutableFloatStateOf(0f) }
            var collapsePx by collapseState
            val collapseDistanceState by rememberUpdatedState(collapseDistancePx)
            val nestedConnection = remember {
                object : NestedScrollConnection {
                    override fun onPreScroll(
                        available: Offset,
                        source: NestedScrollSource,
                    ): Offset {
                        // 上滑先收起封面，收满后才滚动列表。
                        if (available.y < 0f) {
                            val consume = minOf(
                                -available.y,
                                (collapseDistanceState - collapseState.floatValue).coerceAtLeast(0f),
                            )
                            if (consume > 0f) {
                                collapseState.floatValue += consume
                                return Offset(0f, -consume)
                            }
                        }
                        return Offset.Zero
                    }

                    override fun onPostScroll(
                        consumed: Offset,
                        available: Offset,
                        source: NestedScrollSource,
                    ): Offset {
                        // 下滑列表已到顶后，剩余量展开封面。
                        if (available.y > 0f && collapseState.floatValue > 0f) {
                            val expand = minOf(available.y, collapseState.floatValue)
                            collapseState.floatValue -= expand
                            return Offset(0f, expand)
                        }
                        return Offset.Zero
                    }
                }
            }
            val collapseDp = with(density) { collapsePx.toDp().value }
            val progress = if (collapseDistance > 0f) {
                (collapseDp / collapseDistance).coerceIn(0f, 1f)
            } else {
                0f
            }
            val scrollState = rememberScrollState()
            val scrollDp = with(density) { scrollState.value.toDp().value }

            // 层 1：封面（滚动收起为标题条渐变底，杠铃片淡出）。
            val coverCurrentHeight = coverHeight + (barHeight - coverHeight) * progress
            PlanCover(
                coverColor = detail.coverColor,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(coverCurrentHeight.dp),
                plateAlpha = 1f - progress,
            ) {
                val titleY = when {
                    coverHeight >= 292f -> 196f
                    coverHeight >= 232f -> 140f
                    else -> 108f
                }
                val coverTextAlpha = (1f - progress * 1.8f).coerceIn(0f, 1f)
                if (coverTextAlpha > 0f) {
                    Text(
                        text = planName,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(start = 24.dp, end = 24.dp)
                            .offset(y = titleY.dp)
                            .graphicsLayer { alpha = coverTextAlpha },
                        color = Color(0xFFF5F5F5),
                        fontSize = 32.sp,
                        lineHeight = 38.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = metaText,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(start = 24.dp, end = 24.dp)
                            .offset(y = (titleY + 42f).dp)
                            .graphicsLayer { alpha = coverTextAlpha },
                        color = Color(0xFFCDD6DE),
                        fontSize = 13.sp,
                        lineHeight = 18.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }

            // 层 2：抽屉面（顶随收起上移至标题条下，圆角随收起消失）。
            val drawerCurrentTop = maxOf(
                barHeight,
                drawerTop - collapseDp - scrollDp,
            )
            Box(
                modifier = Modifier
                    .offset { IntOffset(0, with(density) { drawerCurrentTop.dp.roundToPx() }) }
                    .fillMaxSize()
                    .clip(
                        RoundedCornerShape(
                            topStart = (28f * (1f - progress)).dp,
                            topEnd = (28f * (1f - progress)).dp,
                        ),
                    )
                    .background(FtColor.levelCard),
            )

            // 层 3：滚动内容（选择器/标题吸顶，动作行在其下滚动）。
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .nestedScroll(nestedConnection)
                    .verticalScroll(scrollState),
            ) {
                Spacer(modifier = Modifier.height(drawerTop.dp))
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .offset { IntOffset(0, with(density) { (-collapseDp).dp.roundToPx() }) },
                ) {
                    Spacer(modifier = Modifier.height(16.dp))
                    // 选择器吸顶：以 scrollOffset 反向偏移抵消列表滚动。
                    Box(
                        modifier = Modifier
                            .zIndex(2f)
                            .offset { IntOffset(0, scrollState.value) }
                            .fillMaxWidth()
                            .background(FtColor.levelCard),
                    ) {
                        PlanDayPickerE2(
                            cells = cells,
                            selectedWeekday = selectedWeekday,
                            todayWeekday = todayWeekday,
                            onSelectWeekday = { weekday ->
                                selectedWeekday = weekday
                                userSelected = true
                            },
                        )
                    }
                    Spacer(modifier = Modifier.height(12.dp))
                    // 列表标题吸顶块：高 40，收起后底发丝线。
                    Box(
                        modifier = Modifier
                            .zIndex(2f)
                            .offset { IntOffset(0, scrollState.value) }
                            .fillMaxWidth()
                            .height(40.dp)
                            .background(FtColor.levelCard),
                    ) {
                        Text(
                            text = heading,
                            modifier = Modifier
                                .align(Alignment.CenterStart)
                                .padding(start = 24.dp, end = 24.dp),
                            color = Color(0xFFF5F5F5),
                            fontSize = 17.sp,
                            lineHeight = 22.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (progress > 0f) {
                            Box(
                                modifier = Modifier
                                    .align(Alignment.BottomCenter)
                                    .fillMaxWidth()
                                    .padding(horizontal = 16.dp)
                                    .height(1.dp)
                                    .background(Color(0xFF262626)),
                            )
                        }
                    }
                    selectedDay.exercises.forEachIndexed { index, exercise ->
                        GroupExerciseRow(
                            index = index,
                            exercise = exercise,
                            rowHeight = rowHeight,
                            clickable = allClickable && exercise.exerciseId != null,
                            onClick = {
                                exercise.exerciseId?.let { exerciseId ->
                                    sheetExerciseId = exerciseId
                                    sheetVisible = true
                                }
                            },
                        )
                        if (index < selectedDay.exercises.lastIndex) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(start = 58.dp, end = 32.dp)
                                    .height(1.dp)
                                    .background(Color(0xFF262626)),
                            )
                        }
                    }
                    // 底部留白 100（CTA 52 + 底距 32 + 16），末行不被 CTA 遮挡；
                    // 内容不足一屏时补 2dp 让滚动手势可达嵌套收起。
                    val contentHeight = pickerTop + 80f + 12f + 40f +
                        selectedDay.exercises.size * rowHeight + 100f
                    val bottomSpacer = maxOf(
                        100f,
                        screenHeightDp - contentHeight + 102f,
                    )
                    Spacer(modifier = Modifier.height(bottomSpacer.dp))
                }
            }

            // 层 4：收起标题条内容（返回钮常驻，计划名/已练随收起淡入）。
            val backTop = 44f + (statusTopDp + 14f - 44f) * progress
            FtBackButton(
                onClick = onBack,
                modifier = Modifier.offset(x = 16.dp, y = backTop.dp),
            )
            if (progress > 0f) {
                val barAlpha = ((progress - 0.45f) / 0.55f).coerceIn(0f, 1f)
                Text(
                    text = planName,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = 76.dp, end = 120.dp)
                        .offset(y = (statusTopDp + 25f).dp)
                        .graphicsLayer { alpha = barAlpha },
                    color = Color(0xFFF5F5F5),
                    fontSize = 19.sp,
                    lineHeight = 24.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (trainedCount > 0) {
                    Text(
                        text = stringResource(
                            R.string.plangroup_progress_count,
                            trainedCount,
                        ),
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .offset(x = (-24).dp, y = (statusTopDp + 28f).dp)
                            .graphicsLayer { alpha = barAlpha },
                        color = Color(0xFFCDD6DE),
                        fontSize = 12.5.sp,
                        lineHeight = 17.sp,
                        maxLines = 1,
                    )
                }
            }

            // 层 5：CTA 固定底。
            CtaBar(
                inUse = vm.isCurrent,
                enabled = !vm.busy && !vm.isCurrent,
                onClick = {
                    scope.launch { vm.usePlan(planId, detail.name) }
                },
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(start = 16.dp, end = 16.dp, bottom = 32.dp),
            )
        }

        ScreenToast(
            message = vm.toast,
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(bottom = 96.dp),
        )

        // 层 6：动作详情弹层（盖住封面/抽屉/CTA；系统返回先关弹层，见
        // ExerciseDetailSheet 内 BackHandler）。无「加入计划」CTA——已在计划内。
        sheetExerciseId?.let { exerciseId ->
            ExerciseDetailSheet(
                exerciseId = exerciseId,
                visible = sheetVisible,
                onClose = { sheetVisible = false },
            )
        }
    }
}

/** 计划名：英文按 plan id 建字符串键，中文逐字用模板 name。 */
@Composable
internal fun planDisplayName(planId: String, fallbackName: String): String {
    if (LocalConfiguration.current.locales[0].language == "zh") return fallbackName
    return when (planId) {
        "preset_upper_lower" -> stringResource(R.string.plangroup_plan_name_upper_lower)
        "preset_ppl" -> stringResource(R.string.plangroup_plan_name_ppl)
        "preset_split_4" -> stringResource(R.string.plangroup_plan_name_split_4)
        "preset_bro_split" -> stringResource(R.string.plangroup_plan_name_split_5)
        else -> fallbackName
    }
}

/** 受众 meta：英文按 plan id 建字符串键，中文逐字用 targetAudience。 */
@Composable
internal fun planAudience(planId: String, fallbackAudience: String): String {
    if (LocalConfiguration.current.locales[0].language == "zh") return fallbackAudience
    return when (planId) {
        "preset_upper_lower" -> stringResource(R.string.plangroup_audience_upper_lower)
        "preset_ppl" -> stringResource(R.string.plangroup_audience_ppl)
        "preset_split_4" -> stringResource(R.string.plangroup_audience_split_4)
        "preset_bro_split" -> stringResource(R.string.plangroup_audience_split_5)
        else -> fallbackAudience
    }
}

/** 训练日全名：按 plan id + 训练日序号建字符串键（模板 dayLabel 只有中文）。 */
@Composable
internal fun planDayLabel(planId: String, dayIndex: Int, fallbackLabel: String): String {
    val resId = when (planId to dayIndex) {
        "preset_upper_lower" to 0 -> R.string.plangroup_day_label_upper_lower_0
        "preset_upper_lower" to 1 -> R.string.plangroup_day_label_upper_lower_1
        "preset_upper_lower" to 2 -> R.string.plangroup_day_label_upper_lower_2
        "preset_upper_lower" to 3 -> R.string.plangroup_day_label_upper_lower_3
        "preset_ppl" to 0 -> R.string.plangroup_day_label_ppl_0
        "preset_ppl" to 1 -> R.string.plangroup_day_label_ppl_1
        "preset_ppl" to 2 -> R.string.plangroup_day_label_ppl_2
        "preset_split_4" to 0 -> R.string.plangroup_day_label_split_4_0
        "preset_split_4" to 1 -> R.string.plangroup_day_label_split_4_1
        "preset_split_4" to 2 -> R.string.plangroup_day_label_split_4_2
        "preset_split_4" to 3 -> R.string.plangroup_day_label_split_4_3
        "preset_bro_split" to 0 -> R.string.plangroup_day_label_split_5_0
        "preset_bro_split" to 1 -> R.string.plangroup_day_label_split_5_1
        "preset_bro_split" to 2 -> R.string.plangroup_day_label_split_5_2
        "preset_bro_split" to 3 -> R.string.plangroup_day_label_split_5_3
        "preset_bro_split" to 4 -> R.string.plangroup_day_label_split_5_4
        else -> null
    }
    return if (resId != null) {
        stringResource(resId)
    } else {
        stripWeekdayPrefix(fallbackLabel)
    }
}

/**
 * 动作行：高 58（小高度 54），序号中性 W54、无肌群小字。
 * [clickable] 时带箭头 + 按压底 #1F1F1F（120ms）+ 读屏按钮语义；
 * 静态时无箭头、无按压，读屏只报动作名与组次。
 */
@Composable
private fun GroupExerciseRow(
    index: Int,
    exercise: FtGroupExercise,
    rowHeight: Float,
    clickable: Boolean,
    onClick: () -> Unit,
) {
    val setsText = stringResource(R.string.plangroup_sets_reps, exercise.sets, exercise.reps)
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val rowBackground by animateColorAsState(
        targetValue = if (clickable && pressed) Color(0xFF1F1F1F) else Color.Transparent,
        animationSpec = tween(120),
        label = "exercise-row-press",
    )
    val viewDetailLabel = stringResource(R.string.plangroup_exercise_view_detail)
    val description = if (clickable) {
        stringResource(
            R.string.plangroup_exercise_a11y_clickable,
            exercise.name,
            setsText,
        )
    } else {
        stringResource(R.string.plangroup_exercise_a11y_static, exercise.name, setsText)
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(rowHeight.dp)
            .background(rowBackground)
            .then(
                if (clickable) {
                    Modifier
                        .semantics {
                            contentDescription = description
                            role = Role.Button
                            onClick(label = viewDetailLabel) {
                                onClick()
                                true
                            }
                        }
                        .clickable(
                            interactionSource = interaction,
                            indication = null,
                            onClick = onClick,
                        )
                } else {
                    Modifier.semantics { contentDescription = description }
                },
            )
            .padding(start = 24.dp, end = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = "%02d".format(index + 1),
            modifier = Modifier.width(24.dp),
            color = FtColor.white54,
            fontSize = 12.sp,
            lineHeight = 16.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
        )
        Spacer(modifier = Modifier.width(10.dp))
        Text(
            text = exercise.name,
            modifier = Modifier.weight(1f),
            color = Color(0xFFF5F5F5),
            fontSize = 15.sp,
            lineHeight = 20.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            text = setsText,
            color = FtColor.white70,
            fontSize = 13.sp,
            lineHeight = 18.sp,
            maxLines = 1,
        )
        if (clickable) {
            Spacer(modifier = Modifier.width(12.dp))
            ChevronRightIcon(
                modifier = Modifier.size(24.dp),
                color = FtColor.white54,
            )
        } else {
            Spacer(modifier = Modifier.width(36.dp))
        }
    }
}

@Composable
private fun ChevronRightIcon(modifier: Modifier = Modifier, color: Color) {
    Canvas(modifier = modifier) {
        val glyph = 12.dp.toPx()
        val cx = size.width / 2f
        val cy = size.height / 2f
        val path = Path().apply {
            moveTo(cx - glyph * 0.22f, cy - glyph / 2f)
            lineTo(cx + glyph * 0.28f, cy)
            lineTo(cx - glyph * 0.22f, cy + glyph / 2f)
        }
        drawPath(
            path = path,
            color = color,
            style = Stroke(
                width = 2.dp.toPx(),
                cap = StrokeCap.Round,
                join = StrokeJoin.Round,
            ),
        )
    }
}

/**
 * CTA：高 52 圆角 16 固定底。「使用此计划」accent 实底深字；
 * 「已启用」#1F1F1F 底 W54 字不可点。启用链路见 [PlanGroupViewModel.usePlan]。
 */
@Composable
private fun CtaBar(
    inUse: Boolean,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(52.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(if (inUse) Color(0xFF1F1F1F) else FtColor.accent)
            .clickableNoRipple(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = stringResource(
                if (inUse) R.string.plangroup_cta_used else R.string.plangroup_cta_use,
            ),
            color = if (inUse) FtColor.white54 else FtColor.onAccent,
            fontSize = 15.sp,
            lineHeight = 20.sp,
            fontWeight = FontWeight.Bold,
        )
    }
}

/** 浮层 toast（启用成功/失败反馈）。 */
@Composable
private fun ScreenToast(
    message: String?,
    modifier: Modifier = Modifier,
) {
    var shown by remember { mutableStateOf("") }
    if (message != null && message != shown) {
        shown = message
    }
    val slideOffset = with(LocalDensity.current) { 10.dp.roundToPx() }
    androidx.compose.animation.AnimatedVisibility(
        visible = message != null,
        modifier = modifier,
        enter = androidx.compose.animation.fadeIn(
            androidx.compose.animation.core.tween(180),
        ) + androidx.compose.animation.slideInVertically(
            androidx.compose.animation.core.tween(180),
        ) { slideOffset },
        exit = androidx.compose.animation.fadeOut(
            androidx.compose.animation.core.tween(180),
        ) + androidx.compose.animation.slideOutVertically(
            androidx.compose.animation.core.tween(180),
        ) { slideOffset },
    ) {
        Box(
            modifier = Modifier
                .clip(FtShape.pill)
                .background(Color(0xF00D1117))
                .padding(horizontal = 16.dp, vertical = 10.dp),
        ) {
            Text(
                text = shown,
                color = FtColor.txtHi,
                fontSize = 13.sp,
                lineHeight = 18.2.sp,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            )
        }
    }
}

// ── 数据（由 PresetPlan 真实数据源派生） ─────────────────────────────────────

/** 一个动作行：[exerciseId] 为内容库解析结果，未解析为 null（整表静态门槛见 [PlanExerciseAlias]）。 */
data class FtGroupExercise(
    val name: String,
    val sets: Int,
    val reps: String,
    val equipment: String?,
    val note: String?,
    val exerciseId: String? = null,
)

/** 一天（数据驱动版）。 */
data class FtGroupDay(
    val title: String,
    val focus: String,
    val exercises: List<FtGroupExercise>,
)

/** 每周节奏格（旧版模型保留兼容；E2 选择器改用 [FtPickerCell]）。 */
data class FtWeekCell(val label: String, val rest: Boolean)

/** 详情页展示模型——由 `PresetPlan` 映射而来。 */
data class FtPlanGroupDetailView(
    val name: String,
    val desc: String,
    val tags: List<String>,
    val weekCells: List<FtWeekCell>,
    val days: List<FtGroupDay>,
    val planId: String = "",
    val coverColor: String = "#1E88E5",
    val targetAudience: String = "",
)

/** 星期标签资源（旧版 DOW 保留兼容）。 */
object FtPlanGroupDetail {
    val DOW: List<Int> = listOf(
        R.string.plangroup_dow_mon,
        R.string.plangroup_dow_tue,
        R.string.plangroup_dow_wed,
        R.string.plangroup_dow_thu,
        R.string.plangroup_dow_fri,
        R.string.plangroup_dow_sat,
        R.string.plangroup_dow_sun,
    )
}

private fun shortDayTag(dayLabel: String): String =
    stripWeekdayPrefix(dayLabel).split("·", "/", " ").firstOrNull()
        ?.trim()?.take(2)?.ifEmpty { dayLabel } ?: dayLabel

private fun dayFocusMuscles(day: TrainingDay): String =
    day.exercises.map { it.targetMuscle }.filter { it.isNotEmpty() }
        .distinct().joinToString(" · ")

private fun buildWeekCells(plan: PresetPlan): List<FtWeekCell> {
    val cells = buildPickerCells(plan)
    return cells.map { cell ->
        FtWeekCell(
            label = if (cell.isRest) {
                "休"
            } else {
                shortDayTag(plan.days[cell.dayIndex!!].dayLabel)
            },
            rest = cell.isRest,
        )
    }
}

/**
 * `PresetPlan` → 详情页展示模型。
 *
 * 动作解析走 [PlanExerciseAlias]（别名表 + 内容库精确名/库内别名）；
 * 器械/要领保留字段兼容旧模型，F 版式不再渲染肌群/器械小字。
 */
private fun buildGroupDetail(plan: PresetPlan): FtPlanGroupDetailView {
    val contents = ContentRepository.exercises()
    val contentByName: Map<String, ExerciseContent> = contents.associateBy { it.nameZh }

    val days: List<FtGroupDay> = plan.days.map { day ->
        FtGroupDay(
            title = day.dayLabel,
            focus = dayFocusMuscles(day),
            exercises = day.exercises.map { ref ->
                val content = contentByName[ref.name]
                FtGroupExercise(
                    name = ref.name,
                    sets = ref.sets,
                    reps = ref.reps,
                    equipment = content
                        ?.equipmentIds
                        ?.firstOrNull()
                        ?.let { id -> ContentRepository.getEquipmentName(id) },
                    note = content?.cues?.firstOrNull(),
                    exerciseId = PlanExerciseAlias.resolve(ref.name, contents),
                )
            },
        )
    }

    return FtPlanGroupDetailView(
        name = plan.name,
        desc = plan.description,
        tags = listOf(
            plan.targetAudience,
            plan.weeklyFrequency,
            "${plan.days.size} 个训练日",
        ),
        weekCells = buildWeekCells(plan),
        days = days,
        planId = plan.id,
        coverColor = plan.coverColor,
        targetAudience = plan.targetAudience,
    )
}
