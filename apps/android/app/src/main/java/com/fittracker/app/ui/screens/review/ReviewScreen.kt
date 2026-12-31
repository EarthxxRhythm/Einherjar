package com.fittracker.app.ui.screens.review

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.fittracker.app.R
import com.fittracker.app.data.service.WeekWindow
import com.fittracker.app.data.service.WeightUnit
import com.fittracker.app.data.service.WeightUtils
import com.fittracker.app.data.service.currentLanguageTag
import com.fittracker.app.ui.FtChromeState
import com.fittracker.app.ui.LocalDockInset
import com.fittracker.app.ui.LocalFtChrome
import com.fittracker.app.ui.components.FtCard
import com.fittracker.app.ui.components.FtSegmentedPill
import com.fittracker.app.ui.components.SegContainer
import com.fittracker.app.ui.components.clickableNoRipple
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtMotion
import com.fittracker.app.ui.theme.FtShape
import com.fittracker.app.ui.theme.FtType
import java.util.Calendar

/** 时间尺度（周/月透镜，管辖 B 结论 / D 计划执行两张周期卡）。 */
internal enum class ReviewScale { WEEK, MONTH }

/**
 * 训练回顾屏（一期改造）。
 *
 * 结构（上→下）：周/月透镜 → B 周期结论 → D 计划执行 → A 进步叙事
 * → C 肌群状态 → Effort → Weight。
 * 透镜管辖 B/D 两张周期卡（周：本周口径 / 月：本月口径）；
 * A/C/Effort/Weight 为状态型，不随透镜，恒定窗口并在卡上标注
 * （A 近 90 天 / C 近 28 天组数 / Effort 近 8 次 / Weight 本周曲线）。
 *
 * 设计系统 v2：四级表面（页 levelPage / 卡 levelCard / 块 levelBlock /
 * 内嵌 levelInset）、无结构描边、卡圆角 24。旧写死 headline、StatsRow
 * 三卡、肌肉三模式假分段、静态 1RM 四行已删除；空态不显示假数据。
 *
 * 是 Tab 一级路由，底栏由 `FtApp` 渲染、本屏不画。
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReviewScreen(
    onNavigate: (String) -> Unit,
    modifier: Modifier = Modifier,
    vm: ReviewViewModel = viewModel(),
) {
    // ── UI 交互态（留屏内）──
    var scale by remember { mutableStateOf(ReviewScale.WEEK) }
    var selectedMuscle by remember { mutableStateOf<String?>(null) }
    var effortMetric by remember { mutableStateOf(EffortMetric.RIR) }
    var goalModalOpen by remember { mutableStateOf(false) }
    var muscleSheetOpen by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) { vm.load() }

    val goalLineY = FtReviewModel.goalLineY(vm.goal, vm.chartLoKg, vm.chartHiKg)
    val muscleRanking = remember(vm.muscleStates) {
        FtReviewInsights.muscleRanking(vm.muscleStates)
    }

    val scrollState = rememberScrollState()
    val chrome = LocalFtChrome.current
    LaunchedEffect(scrollState) { observeChromeOnScroll(scrollState, chrome) }

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(FtColor.levelPage),
    ) {
        ReviewScaffold(
            scale = scale,
            onScale = { scale = it },
            scrollState = scrollState,
        ) {
            // B 周期结论：透镜管辖的周期卡之一。
            ConclusionCard(
                isMonth = scale == ReviewScale.MONTH,
                conclusion = if (scale == ReviewScale.WEEK) vm.weekConclusion else vm.monthConclusion,
            )
            // D 计划执行：透镜管辖（周=本周一至周日 / 月=本月全部日期，时间轴）。
            val planSummary = if (scale == ReviewScale.MONTH) vm.planMonth else vm.planWeek
            planSummary?.let {
                PlanWeekCard(summary = it, isMonth = scale == ReviewScale.MONTH)
            }
            // A 进步叙事：恒定近 90 天。
            ProgressCard(
                events = vm.prEvents,
                milestones = vm.milestones,
                weightUnit = vm.weightUnit,
            )
            // C 肌群状态：距上次训练天数着色 + 近 28 天加权组数。
            MuscleStatusCard(
                states = vm.muscleStates,
                groupStates = vm.muscleGroupStates,
                selected = selectedMuscle,
                onSelect = { selectedMuscle = it },
                onOpenRanking = { muscleSheetOpen = true },
            )
            EffortCard(metric = effortMetric, rpeValues = vm.effortLevels, onMetric = { effortMetric = it })
            WeightGoalCard(
                goal = vm.goal,
                goalLineY = goalLineY,
                points = vm.weightPoints,
                currentText = vm.weightCurrent ?: FtReviewModel.EMPTY_VALUE,
                deltaText = vm.weightDelta,
                onOpenGoal = { goalModalOpen = true },
            )
        }

        if (goalModalOpen) {
            GoalModal(
                initial = vm.goal,
                onDismiss = { goalModalOpen = false },
                onSave = { value ->
                    vm.saveGoal(value)
                    goalModalOpen = false
                },
            )
        }

        if (muscleSheetOpen) {
            ModalBottomSheet(
                onDismissRequest = { muscleSheetOpen = false },
                sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                containerColor = FtColor.levelCard,
                dragHandle = { BottomSheetDefaults.DragHandle() },
            ) {
                MuscleRankingSheet(ranking = muscleRanking)
            }
        }
    }
}

/**
 * 滚动驱动 chrome 收起：方向 + 阈值写入 [chrome] 的收起态。
 * 首帧基准取当前滚动值，避免 tab 切回恢复位置时被读成大幅下滑。
 */
internal suspend fun observeChromeOnScroll(scrollState: ScrollState, chrome: FtChromeState) {
    var last = scrollState.value
    snapshotFlow { scrollState.value }.collect { value ->
        val dy = value - last
        when {
            value <= 4 -> chrome.updateCollapsed(false)
            dy > 6 && value > 24 -> chrome.updateCollapsed(true)
            dy < -6 -> chrome.updateCollapsed(false)
        }
        last = value
    }
}

// ── 骨架与透镜 ──────────────────────────────────────────────────

/**
 * 回顾页骨架：周/月透镜胶囊浮层 + 可滚动卡片区。
 * 胶囊固定顶端水平居中，滚动时卡片从其下方穿过，向下浏览时淡出。
 */
@Composable
internal fun ReviewScaffold(
    scale: ReviewScale,
    onScale: (ReviewScale) -> Unit,
    scrollState: ScrollState,
    tagPrefix: String = "review",
    content: @Composable () -> Unit,
) {
    val chrome = LocalFtChrome.current
    val statusBarHeight = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val expandedHeight = statusBarHeight + 8.dp + 50.dp + 16.3.dp
    val headerAlpha by animateFloatAsState(
        targetValue = if (chrome.collapsed) 0f else 1f,
        animationSpec = tween(FtMotion.DURATION_CHROME, easing = FtMotion.EASE_PANEL),
        label = "$tagPrefix-header-alpha",
    )

    Box(modifier = Modifier.fillMaxSize()) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(scrollState),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(
                        start = 16.3.dp,
                        end = 16.3.dp,
                        top = expandedHeight,
                        bottom = 36.3.dp + LocalDockInset.current,
                    ),
                verticalArrangement = Arrangement.spacedBy(16.3.dp),
            ) {
                content()
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.3.dp, end = 16.3.dp, top = statusBarHeight + 8.dp, bottom = 16.3.dp)
                .graphicsLayer {
                    alpha = headerAlpha
                    translationY = -10.dp.toPx() * (1f - headerAlpha)
                }
                .testTag("$tagPrefix-toolbar"),
        ) {
            ScaleToolbar(scale = scale, onScale = onScale, tagPrefix = tagPrefix)
        }
    }
}

/** 周/月透镜：共享分段组件，胶囊浮层需不透明底（页面同色）。 */
@Composable
private fun ScaleToolbar(scale: ReviewScale, onScale: (ReviewScale) -> Unit, tagPrefix: String = "review") {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        FtSegmentedPill(
            labels = listOf(stringResource(R.string.review_scale_week), stringResource(R.string.review_scale_month)),
            selectedIndex = if (scale == ReviewScale.WEEK) 0 else 1,
            onSelect = { onScale(if (it == 0) ReviewScale.WEEK else ReviewScale.MONTH) },
            modifier = Modifier.testTag("$tagPrefix-scale-pill"),
            container = SegContainer.Full,
            trackFill = FtColor.levelPage,
        )
    }
}

// ── 共用卡片外壳（v2：卡级表面、无结构描边、圆角 24） ─────────────

@Composable
private fun ReviewCard(content: @Composable () -> Unit) {
    FtCard(
        modifier = Modifier.fillMaxWidth(),
        containerColor = FtColor.levelCard,
        borderColor = Color.Transparent,
        shape = RoundedCornerShape(24.dp),
        padding = 16.3.dp,
    ) {
        content()
    }
}

/** 卡标题 + 右侧数据标签（如计划名）。 */
@Composable
private fun CardTitle(title: String, meta: String? = null) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(bottom = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(
            text = title,
            style = FtType.natural(14.5f, 700).copy(lineHeight = 15.95.sp),
            color = FtReviewColors.label,
        )
        if (meta != null) {
            Text(
                text = meta,
                style = FtType.natural(10.9f),
                color = FtReviewColors.label3,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/** 卡内空态一行（不显示假数据）。 */
@Composable
private fun EmptyLine(text: String) {
    Text(
        text = text,
        style = FtType.natural(12f).copy(lineHeight = 17.4.sp),
        color = FtReviewColors.label3,
    )
}

// ── B 周期结论卡 ────────────────────────────────────────────────

/**
 * 数据生成的一句话结论（完成率 / 容量环比 / 欠练肌群，缺失分句省略）
 * + 四指标小字行（次数 / 总时长 / 总容量 / 完成率）。
 * 全缺失时显示体面空态。替代旧写死 headline 与 StatsRow 三卡。
 */
@Composable
private fun ConclusionCard(isMonth: Boolean, conclusion: PeriodConclusion?) {
    ReviewCard {
        val sentence = conclusionSentenceText(conclusion, isMonth)
        Text(
            text = sentence ?: stringResource(R.string.review_conclusion_empty),
            style = FtType.natural(20f, 700).copy(
                lineHeight = 26.sp,
                letterSpacing = (-0.2).sp,
            ),
            color = FtColor.txtHi,
        )
        if (conclusion != null) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                MetricCell(
                    label = stringResource(R.string.review_metric_sessions),
                    value = stringResource(R.string.review_value_sessions, conclusion.sessionCount),
                    modifier = Modifier.weight(1f),
                )
                MetricCell(
                    label = stringResource(R.string.review_metric_duration),
                    value = stringResource(R.string.review_value_minutes, conclusion.durationSeconds / 60),
                    modifier = Modifier.weight(1f),
                )
                MetricCell(
                    label = stringResource(R.string.review_metric_volume),
                    value = stringResource(
                        R.string.review_value_tons,
                        FtReviewInsights.tonsValueText(conclusion.volumeKgReps),
                    ),
                    modifier = Modifier.weight(1f),
                )
                MetricCell(
                    label = stringResource(R.string.review_metric_completion),
                    value = conclusion.completionRate?.let { "$it%" }
                        ?: FtReviewModel.EMPTY_VALUE,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

/** 结论分句渲染（当前语言）；无分句返回 null。 */
@Composable
private fun conclusionSentenceText(conclusion: PeriodConclusion?, isMonth: Boolean): String? {
    if (conclusion == null) return null
    val clauses = conclusion.clauses()
    if (clauses.isEmpty()) return null
    val parts = clauses.map { clause ->
        when (clause) {
            is ConclusionClause.Completion ->
                stringResource(R.string.review_clause_completion, clause.ratePercent)
            is ConclusionClause.VolumeChange -> when {
                clause.percent == 0 -> stringResource(
                    if (isMonth) R.string.review_clause_volume_flat_month
                    else R.string.review_clause_volume_flat_week,
                )
                else -> stringResource(
                    if (isMonth) R.string.review_clause_volume_month
                    else R.string.review_clause_volume_week,
                    FtReviewInsights.signedPercentText(clause.percent),
                )
            }
            is ConclusionClause.Neglected -> stringResource(
                R.string.review_clause_neglected,
                coarseMuscleLabelText(clause.muscleId),
                clause.daysSince,
            )
        }
    }
    return parts.joinToString(stringResource(R.string.review_clause_separator)) +
        stringResource(R.string.review_clause_suffix)
}

@Composable
private fun MetricCell(label: String, value: String, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(FtColor.levelBlock)
            .padding(horizontal = 10.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Text(
            text = label,
            style = FtType.natural(10.9f),
            color = FtColor.white48,
            maxLines = 1,
        )
        Text(
            text = value,
            style = FtType.natural(15f, 700, FtType.num).copy(lineHeight = 17.sp),
            color = FtColor.txtHi,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

// ── D 计划执行卡 ────────────────────────────────────────────────

/**
 * D 计划执行卡（候选 C 时间轴，透镜管辖）：卡面只留标题 + 计划名 +
 * 时间轴，不显示完成率数字（数据口径不变，[PlanWeekSummary] 纯函数不动）。
 * 周模式一条轴 7 节点（周一至周日），月模式按周拆 5–6 条轴（首行按
 * 周一对齐补空白位，轴线仍贯通整行）。
 * 状态映射：DONE accent 填充 + 深色勾 / MISSED 暖灰褐填充 + 暖色中心点 /
 * TRAINED_OFF_PLAN 深绿填充 + accent 中心点 / PLANNED_FUTURE 块面填充 +
 * 灰描边环 / 今天计划日未练（MISSED + isToday）块面填充 + accent 描边环
 * 空心（待完成，不画未练色）；非计划日 EXTRA accent 小点、REST 灰小点。
 * 无计划 / 无训练日 / 未到期时轴下保留现有引导句，轴上仍是真实训练点。
 */
@Composable
private fun PlanWeekCard(summary: PlanWeekSummary, isMonth: Boolean) {
    ReviewCard {
        CardTitle(
            title = stringResource(R.string.review_plan_title),
            meta = summary.planName,
        )
        val dayLabels = WeekWindow.dayLabels(
            com.fittracker.app.data.service.WeekStart.MONDAY,
            currentLanguageTag(),
        )
        if (isMonth) {
            PlanMonthTimeline(summary = summary)
        } else {
            PlanTimelineRow(
                entries = summary.days.mapIndexed { index, day ->
                    val label = dayLabels.getOrElse(index) { "" }
                    PlanTimelineEntry(day = day, label = label, descriptionLabel = label)
                },
                isMonth = false,
            )
        }
        // 完成率不可算（无计划 / 无训练日 / 未到期）才显示引导句；
        // 可算时卡面不出现任何完成率数字或解释小字。
        val guide = when {
            !summary.hasPlan -> stringResource(R.string.review_plan_no_plan)
            !summary.hasSchedule -> stringResource(R.string.review_plan_no_schedule)
            summary.completionRate == null -> stringResource(R.string.review_plan_no_elapsed)
            else -> null
        }
        if (guide != null) {
            Text(
                text = guide,
                modifier = Modifier.padding(top = 8.dp),
                style = FtType.natural(12f, 600),
                color = FtReviewColors.label3,
            )
        }
    }
}

/** 时间轴一个节点位：[day] 为 null 是月模式对齐空白位（只占位、无语义）。 */
private data class PlanTimelineEntry(
    val day: PlanWeekDay?,
    val label: String,
    val descriptionLabel: String,
)

/**
 * 月模式时间轴：按周拆行（行距 46dp），每行一条横线 + 7 节点位，
 * 节点下日期数字。首日按周一对齐补空白位（[PlanWeekDay.jsDayOfWeek]
 * 周一=1 → 偏移 0，周日=0 → 偏移 6）；末行补齐空白位保持节点等距。
 */
@Composable
private fun PlanMonthTimeline(summary: PlanWeekSummary) {
    val leadingBlanks = summary.days.firstOrNull()
        ?.let { (it.jsDayOfWeek + 6) % 7 } ?: 0
    val cells: List<PlanWeekDay?> =
        List<PlanWeekDay?>(leadingBlanks) { null } + summary.days
    cells.chunked(7).forEach { rowCells ->
        val padded = rowCells + List<PlanWeekDay?>(7 - rowCells.size) { null }
        PlanTimelineRow(
            entries = padded.map { day ->
                if (day == null) {
                    PlanTimelineEntry(day = null, label = "", descriptionLabel = "")
                } else {
                    val cal = Calendar.getInstance().apply { timeInMillis = day.dateMillis }
                    val dayOfMonth = cal.get(Calendar.DAY_OF_MONTH)
                    PlanTimelineEntry(
                        day = day,
                        label = dayOfMonth.toString(),
                        descriptionLabel = stringResource(
                            R.string.review_date_md,
                            cal.get(Calendar.MONTH) + 1,
                            dayOfMonth,
                        ),
                    )
                }
            },
            isMonth = true,
        )
    }
}

/**
 * 一条时间轴：2dp 横线 + 7 个等距节点位（首尾节点距卡内边 20dp 内缩），
 * 节点下标签（周=星期字 11sp / 月=日期数字 9sp，今天 accent 粗体）。
 * 计划日大节点半径周 12dp / 月 10dp；非计划日小点见 [drawPlanNode]。
 * 读屏 / 触控区域按格扩展：每列等分宽度、行高全高（周 54dp / 月 46dp），
 * 语义文案沿用六种状态口径（[planDayDescription]）；可见标签不单独读屏，
 * 避免与节点语义重复。
 */
@Composable
private fun PlanTimelineRow(entries: List<PlanTimelineEntry>, isMonth: Boolean) {
    val rowHeight = if (isMonth) 46.dp else 54.dp
    val axisY = 20.dp
    BoxWithConstraints(
        modifier = Modifier
            .fillMaxWidth()
            .height(rowHeight),
    ) {
        // 节点中心：首尾内缩 20dp，其余等距（候选 C xs 换算到卡内相对）。
        val inset = 20.dp
        val spacing = (maxWidth - inset * 2) / 6
        val centers = List(entries.size) { inset + spacing * it }
        Canvas(modifier = Modifier.fillMaxSize()) {
            val axisYPx = axisY.toPx()
            if (centers.size > 1) {
                drawLine(
                    color = FtColor.planTimelineTrack,
                    start = Offset(centers.first().toPx(), axisYPx),
                    end = Offset(centers.last().toPx(), axisYPx),
                    strokeWidth = 2.dp.toPx(),
                )
            }
            entries.forEachIndexed { index, entry ->
                val day = entry.day ?: return@forEachIndexed
                drawPlanNode(
                    center = Offset(centers[index].toPx(), axisYPx),
                    day = day,
                    isMonth = isMonth,
                )
            }
        }
        entries.forEachIndexed { index, entry ->
            val day = entry.day ?: return@forEachIndexed
            Text(
                text = entry.label,
                modifier = Modifier
                    .offset(x = centers[index] - 24.dp, y = axisY + if (isMonth) 11.dp else 15.dp)
                    .width(48.dp)
                    .clearAndSetSemantics { },
                style = if (isMonth) {
                    FtType.natural(9f, if (day.isToday) 700 else 400, FtType.num)
                        .copy(lineHeight = 11.sp)
                } else {
                    FtType.natural(11f, if (day.isToday) 700 else 400)
                        .copy(lineHeight = 13.sp)
                },
                color = if (day.isToday) FtColor.accent else FtColor.planTimelineMuted,
                textAlign = TextAlign.Center,
                maxLines = 1,
            )
        }
        Row(modifier = Modifier.fillMaxSize()) {
            entries.forEach { entry ->
                val day = entry.day
                if (day == null) {
                    Box(modifier = Modifier.weight(1f).fillMaxHeight())
                } else {
                    val description = planDayDescription(day, entry.descriptionLabel)
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .semantics { contentDescription = description },
                    )
                }
            }
        }
    }
}

/** 时间轴节点绘制（状态 → 填充 / 中心点 / 描边环，几何见候选 C）。 */
private fun DrawScope.drawPlanNode(center: Offset, day: PlanWeekDay, isMonth: Boolean) {
    val bigRadius = (if (isMonth) 10.dp else 12.dp).toPx()
    when (day.state) {
        PlanDayState.DONE -> {
            drawCircle(color = FtColor.accent, radius = bigRadius, center = center)
            val r = bigRadius * 0.62f
            val checkWidth = 2.2.dp.toPx()
            drawLine(
                color = FtColor.onAccent,
                start = Offset(center.x - r * 0.55f, center.y + r * 0.05f),
                end = Offset(center.x - r * 0.15f, center.y + r * 0.45f),
                strokeWidth = checkWidth,
                cap = StrokeCap.Round,
            )
            drawLine(
                color = FtColor.onAccent,
                start = Offset(center.x - r * 0.15f, center.y + r * 0.45f),
                end = Offset(center.x + r * 0.6f, center.y - r * 0.45f),
                strokeWidth = checkWidth,
                cap = StrokeCap.Round,
            )
        }
        PlanDayState.MISSED -> if (day.isToday) {
            // 今天计划日未练 = 待完成：块面填充 + accent 描边环空心。
            drawCircle(color = FtColor.levelBlock, radius = bigRadius, center = center)
            drawCircle(
                color = FtColor.accent,
                radius = bigRadius - 0.9.dp.toPx(),
                center = center,
                style = Stroke(width = 1.8.dp.toPx()),
            )
        } else {
            drawCircle(color = FtColor.planTimelineMissed, radius = bigRadius, center = center)
            drawCircle(color = FtColor.planTimelineMissedDot, radius = 3.4.dp.toPx(), center = center)
        }
        PlanDayState.TRAINED_OFF_PLAN -> {
            drawCircle(color = FtColor.planTimelineOffPlan, radius = bigRadius, center = center)
            drawCircle(color = FtColor.accent, radius = 3.6.dp.toPx(), center = center)
        }
        PlanDayState.PLANNED_FUTURE -> {
            drawCircle(color = FtColor.levelBlock, radius = bigRadius, center = center)
            drawCircle(
                color = FtColor.planTimelineMuted,
                radius = bigRadius - 0.9.dp.toPx(),
                center = center,
                style = Stroke(width = 1.8.dp.toPx()),
            )
        }
        PlanDayState.EXTRA -> drawCircle(
            color = FtColor.accent,
            radius = (if (isMonth) 3.2.dp else 3.6.dp).toPx(),
            center = center,
        )
        PlanDayState.REST -> drawCircle(
            color = FtColor.planTimelineRestDot,
            radius = (if (isMonth) 1.8.dp else 2.dp).toPx(),
            center = center,
        )
    }
}

/** 计划节点读屏文案（[label] 周模式为星期标签，月模式为日期）。 */
@Composable
private fun planDayDescription(day: PlanWeekDay, label: String): String = when (day.state) {
    PlanDayState.DONE -> stringResource(R.string.review_plan_day_done, label)
    PlanDayState.TRAINED_OFF_PLAN -> stringResource(R.string.review_plan_day_off_plan, label)
    PlanDayState.MISSED -> stringResource(R.string.review_plan_day_missed, label)
    PlanDayState.PLANNED_FUTURE -> stringResource(R.string.review_plan_day_future, label)
    PlanDayState.EXTRA -> stringResource(R.string.review_plan_day_extra, label)
    PlanDayState.REST -> stringResource(R.string.review_plan_day_rest, label)
}

// ── A 进步叙事卡 ────────────────────────────────────────────────

/**
 * 近 90 天 PR 突破事件时间线（最多 5 条）+ 累计里程碑行。
 * 替代旧 OneRmCard 静态四行；无 PR 事件显示空态，里程碑仍按真实累计。
 */
@Composable
private fun ProgressCard(
    events: List<PrEvent>,
    milestones: ReviewMilestones?,
    weightUnit: WeightUnit,
) {
    ReviewCard {
        CardTitle(title = stringResource(R.string.review_progress_title))
        if (events.isEmpty()) {
            EmptyLine(stringResource(R.string.review_pr_empty))
        } else {
            events.forEachIndexed { index, event ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .clip(CircleShape)
                            .background(FtColor.accent),
                    )
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = event.exerciseName,
                            style = FtType.natural(14f, 600),
                            color = FtReviewColors.label,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = prEventDetailText(event, weightUnit) +
                                " · " + dateMdText(event.dateMillis),
                            style = FtType.natural(11f),
                            color = FtReviewColors.label3,
                        )
                    }
                    // both 事件两值已在详情行带原值展示，不再单列大数值。
                    if (event.type != PrType.BOTH) Row(verticalAlignment = Alignment.Bottom) {
                        Text(
                            text = FtReviewModel.prValueText(event.valueKg, weightUnit),
                            style = FtType.natural(17f, 700, FtType.num).copy(letterSpacing = (-0.34).sp),
                            color = FtReviewColors.label,
                        )
                        Text(
                            text = WeightUtils.unitLabel(weightUnit),
                            modifier = Modifier.padding(start = 2.dp),
                            style = FtType.natural(11f, 500),
                            color = FtReviewColors.acc,
                        )
                    }
                }
                if (index < events.lastIndex) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(1.dp)
                            .background(FtColor.divider),
                    )
                }
            }
        }
        if (milestones != null) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 10.dp, bottom = 10.dp)
                    .height(1.dp)
                    .background(FtColor.divider),
            )
            Text(
                text = stringResource(
                    R.string.review_milestone,
                    FtReviewInsights.tonsValueText(milestones.totalVolumeKgReps),
                    milestones.sessionCount,
                    milestones.totalReps,
                ),
                style = FtType.natural(12f, 600),
                color = FtColor.white70,
            )
        }
    }
}

/**
 * PR 事件详情行：单项突破为类型名（大数值在行右）；
 * both 突破两值带原值一并展示（与鸿蒙 `eventDetail` 同口径）。
 */
@Composable
private fun prEventDetailText(event: PrEvent, weightUnit: WeightUnit): String {
    if (event.type != PrType.BOTH) {
        return stringResource(
            if (event.type == PrType.E1RM) R.string.review_pr_e1rm
            else R.string.review_pr_max_weight,
        )
    }
    val unit = WeightUtils.unitLabel(weightUnit)
    fun value(kg: Double): String = FtReviewModel.prValueText(kg, weightUnit) + " " + unit
    return stringResource(
        R.string.review_pr_both_detail,
        value(event.e1rmKg),
        value(event.previousE1rmKg),
        value(event.maxWeightKg),
        value(event.previousMaxWeightKg),
    )
}

@Composable
private fun dateMdText(millis: Long): String {
    val cal = Calendar.getInstance().apply { timeInMillis = millis }
    return stringResource(
        R.string.review_date_md,
        cal.get(Calendar.MONTH) + 1,
        cal.get(Calendar.DAY_OF_MONTH),
    )
}

// ── C 肌群状态卡 ────────────────────────────────────────────────

/**
 * 身体图按 18 部位「距上次训练天数」着色（越久越警示，图例注明），
 * 点选详情同为 18 部位；下方欠练 Top3 按 6 粗肌群（胸/背/肩/手臂/腿/核心，
 * 与鸿蒙一致）。排行抽屉仍为全部 18 部位。
 */
@Composable
private fun MuscleStatusCard(
    states: List<MuscleState>,
    groupStates: List<MuscleGroupState>,
    selected: String?,
    onSelect: (String) -> Unit,
    onOpenRanking: () -> Unit,
) {
    ReviewCard {
        CardTitle(title = stringResource(R.string.review_muscle_title))
        BodyMapView(
            states = states,
            selected = selected,
            onSelect = onSelect,
        )
        MuscleRecencyLegend(modifier = Modifier.padding(top = 12.dp))
        val selectedState = states.firstOrNull { it.id == selected }
        if (selectedState != null) {
            MuscleStateRow(state = selectedState)
        }
        val hasTrained = groupStates.any { it.daysSince != null }
        if (!hasTrained) {
            EmptyLine(stringResource(R.string.review_muscle_empty))
        } else {
            Text(
                text = stringResource(R.string.review_muscle_neglected_title),
                modifier = Modifier.padding(top = 14.dp, bottom = 2.dp),
                style = FtType.natural(12f, 700),
                color = FtReviewColors.label2,
            )
            FtReviewInsights.neglectedGroupTop(groupStates, 3).forEach { state ->
                MuscleGroupStateRow(state = state)
            }
            Text(
                text = stringResource(R.string.review_muscle_ranking_open, states.size),
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .clickableNoRipple(onClick = onOpenRanking)
                    .padding(top = 10.dp, bottom = 2.dp),
                style = FtType.natural(12f),
                color = FtReviewColors.acc,
                textAlign = TextAlign.Center,
            )
        }
    }
}

/** 天数色阶图例：与身体图同源同色。 */
@Composable
private fun MuscleRecencyLegend(modifier: Modifier = Modifier) {
    val items = listOf(
        4 to R.string.review_muscle_legend_fresh,
        3 to R.string.review_muscle_legend_3_6,
        2 to R.string.review_muscle_legend_7_13,
        1 to R.string.review_muscle_legend_14,
        0 to R.string.review_muscle_never,
    )
    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        items.forEach { (level, labelRes) ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Box(
                    modifier = Modifier
                        .requiredSize(10.dp)
                        .clip(RoundedCornerShape(3.dp))
                        .background(FtReviewColors.recencyLegendFill(level)),
                )
                Text(
                    text = stringResource(labelRes),
                    style = FtType.natural(10.9f),
                    color = FtReviewColors.label3,
                    maxLines = 1,
                )
            }
        }
    }
}

/** 部位行（点选详情/排行抽屉，18 部位）：名称 + 新鲜度条 + 天数/加权组数。 */
@Composable
private fun MuscleStateRow(state: MuscleState) {
    MuscleRow(
        label = muscleLabelText(state.id),
        level = state.level,
        daysSince = state.daysSince,
        weightedSets28 = state.weightedSets28,
    )
}

/** 粗肌群行（欠练 Top3，6 粗肌群）：名称 + 新鲜度条 + 天数/加权组数。 */
@Composable
private fun MuscleGroupStateRow(state: MuscleGroupState) {
    MuscleRow(
        label = coarseMuscleLabelText(state.id),
        level = state.level,
        daysSince = state.daysSince,
        weightedSets28 = state.weightedSets28,
    )
}

@Composable
private fun MuscleRow(label: String, level: Int, daysSince: Int?, weightedSets28: Double) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 6.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        Text(
            text = label,
            modifier = Modifier.weight(1f),
            style = FtType.natural(14f),
            color = FtReviewColors.label,
            maxLines = 1,
        )
        Box(
            modifier = Modifier
                .size(width = 56.dp, height = 5.dp)
                .clip(RoundedCornerShape(3.dp))
                .background(FtColor.levelBlock),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth(level / 4f)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(3.dp))
                    .background(FtReviewColors.recencyFill(level)),
            )
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(
                text = muscleDaysText(daysSince),
                style = FtType.natural(12f, 600),
                color = FtReviewColors.label2,
                maxLines = 1,
            )
            Text(
                text = stringResource(
                    R.string.review_muscle_weighted_sets,
                    FtReviewInsights.weightedSetsText(weightedSets28),
                ),
                style = FtType.natural(10.9f),
                color = FtReviewColors.label3,
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun muscleLabelText(id: String): String {
    val labelRes = FtReviewModel.muscleLabelRes(id)
    return if (labelRes != null) stringResource(labelRes) else id
}

@Composable
private fun coarseMuscleLabelText(id: String): String {
    val labelRes = FtReviewModel.coarseMuscleLabelRes(id)
    return if (labelRes != null) stringResource(labelRes) else id
}

@Composable
private fun muscleDaysText(daysSince: Int?): String = when (val days = daysSince) {
    null -> stringResource(R.string.review_muscle_never)
    0 -> stringResource(R.string.review_muscle_today)
    1 -> stringResource(R.string.review_muscle_yesterday)
    else -> stringResource(R.string.review_muscle_days_ago, days)
}

/** 排行抽屉：全部 18 部位按距上次训练天数从久到新。 */
@Composable
private fun MuscleRankingSheet(ranking: List<MuscleState>) {
    Column(modifier = Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.3.dp, vertical = 8.dp),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                text = stringResource(R.string.review_muscle_ranking_title),
                style = FtType.natural(16f, 700),
                color = FtColor.txtHi,
            )
        }
        LazyColumn(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = 420.dp)
                .padding(bottom = 16.3.dp),
        ) {
            items(ranking) { state ->
                Column(modifier = Modifier.padding(horizontal = 16.3.dp)) {
                    MuscleStateRow(state = state)
                }
            }
        }
    }
}

// ── 体重与目标（保留，表面归 v2） ────────────────────────────────

@Composable
private fun WeightGoalCard(
    goal: Double,
    goalLineY: Float,
    points: List<Pair<Float, Float>>,
    currentText: String,
    deltaText: String,
    onOpenGoal: () -> Unit,
) {
    val goalA11y = stringResource(R.string.review_weight_goal_a11y_open)
    ReviewCard {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                text = stringResource(R.string.review_weight_title),
                style = FtType.natural(14.5f, 700).copy(lineHeight = 15.95.sp),
                color = FtReviewColors.label,
            )
            Box(
                modifier = Modifier
                    .height(36.dp)
                    .clip(FtShape.pill)
                    .background(FtColor.accent10)
                    .semantics { contentDescription = goalA11y }
                    .clickableNoRipple(onClick = onOpenGoal)
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = if (goal > 0.0) {
                        stringResource(R.string.review_weight_goal_label, FtReviewModel.goalValueText(goal))
                    } else {
                        stringResource(R.string.review_weight_goal_empty_label)
                    },
                    style = FtType.natural(13f, 600, FtType.num).copy(letterSpacing = 0.13.sp),
                    color = FtColor.accent,
                )
            }
        }

        WeightChart(
            goalLineY = goalLineY,
            points = points,
            modifier = Modifier.padding(top = 6.dp),
        )

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 8.dp),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Row(verticalAlignment = Alignment.Bottom) {
                Text(
                    text = stringResource(FtReviewModel.WEIGHT_FOOT_LEFT_RES) + " ",
                    style = FtType.natural(12f),
                    color = FtReviewColors.label3,
                )
                Text(
                    text = currentText,
                    style = FtType.natural(17f, 600).copy(letterSpacing = (-0.17).sp),
                    color = FtReviewColors.label,
                )
            }
            Text(
                text = deltaText,
                style = FtType.natural(12f),
                color = FtReviewColors.label3,
            )
        }
    }
}

/** 体重曲线：网格线 → 目标虚线 → 面积 → 折线 + 数据点（342×132 viewBox）。 */
@Composable
private fun WeightChart(
    goalLineY: Float,
    points: List<Pair<Float, Float>>,
    modifier: Modifier = Modifier,
) {
    Canvas(
        modifier = modifier
            .fillMaxWidth()
            .aspectRatio(FtReviewModel.WEIGHT_VIEW_W / FtReviewModel.WEIGHT_VIEW_H),
    ) {
        val k = size.width / FtReviewModel.WEIGHT_VIEW_W
        fun px(v: Float) = v * k

        FtReviewModel.WEIGHT_GRID_YS.forEach { y ->
            drawLine(
                color = FtColor.hairline,
                start = Offset(px(12f), px(y)),
                end = Offset(px(330f), px(y)),
                strokeWidth = px(1f),
            )
        }

        if (goalLineY >= 0f) {
            drawLine(
                color = FtColor.white32,
                start = Offset(px(12f), px(goalLineY)),
                end = Offset(px(330f), px(goalLineY)),
                strokeWidth = px(1f),
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(px(4f), px(4f))),
            )
        }

        if (points.isNotEmpty()) {
            val area = Path().apply {
                points.forEachIndexed { i, (x, y) ->
                    if (i == 0) moveTo(px(x), px(y)) else lineTo(px(x), px(y))
                }
                lineTo(px(330f), px(FtReviewModel.WEIGHT_AREA_BASE_Y))
                lineTo(px(12f), px(FtReviewModel.WEIGHT_AREA_BASE_Y))
                close()
            }
            drawPath(area, FtColor.accent12)

            val line = Path().apply {
                points.forEachIndexed { i, (x, y) ->
                    if (i == 0) moveTo(px(x), px(y)) else lineTo(px(x), px(y))
                }
            }
            drawPath(
                line,
                FtColor.accent,
                style = Stroke(width = px(2.5f), cap = StrokeCap.Round, join = StrokeJoin.Round),
            )

            points.forEach { (x, y) ->
                drawCircle(FtColor.accent, radius = px(3f), center = Offset(px(x), px(y)))
            }
        }
    }
}

// ── 努力程度（保留，表面归 v2） ──────────────────────────────────

@Composable
private fun EffortCard(metric: EffortMetric, rpeValues: List<Int>, onMetric: (EffortMetric) -> Unit) {
    val view = remember(metric, rpeValues) { FtReviewModel.effortFrom(metric, rpeValues) }
    ReviewCard {
        CardTitle(title = stringResource(R.string.review_effort_title))
        FtSegmentedPill(
            labels = EffortMetric.entries.map { it.display },
            trackFill = FtColor.levelBlock,
            selectedIndex = EffortMetric.entries.indexOf(metric),
            onSelect = { onMetric(EffortMetric.entries[it]) },
            fillWidth = true,
            buttonHeight = 36.dp,
            buttonPadH = 12.dp,
            inactiveColor = FtReviewColors.label2,
            contentDescription = stringResource(R.string.review_effort_a11y_scale),
        )
        Row(
            modifier = Modifier.padding(top = 14.dp),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = view?.average ?: FtReviewModel.EMPTY_VALUE,
                style = FtType.natural(30f, 700, FtType.num).copy(letterSpacing = (-0.6).sp),
                color = FtReviewColors.label,
            )
            Text(
                text = stringResource(FtReviewModel.EFFORT_UNIT_RES, metric.display),
                style = FtType.natural(12f),
                color = FtReviewColors.label3,
            )
        }
        if (view != null) {
            EffortBars(percents = view.barPercents, labels = view.barLabels)
        } else {
            Text(
                text = stringResource(R.string.review_empty_hint),
                modifier = Modifier.padding(top = 14.dp),
                style = FtType.natural(11.5f),
                color = FtReviewColors.label3,
            )
        }
    }
}

/** 努力程度柱区：一列总高 96，柱高按轨道 78 换算。 */
@Composable
internal fun EffortBars(
    percents: List<Int>,
    labels: List<String>,
    tagPrefix: String = "effort-bar",
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 14.dp)
            .height(FtReviewModel.EFFORT_BAR_COLUMN_HEIGHT.dp),
        verticalAlignment = Alignment.Bottom,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        percents.forEachIndexed { index, percent ->
            Column(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight(),
                verticalArrangement = Arrangement.Bottom,
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(FtReviewModel.effortBarHeight(percent).dp)
                        .clip(RoundedCornerShape(6.dp))
                        .background(FtReviewColors.acc)
                        .testTag("$tagPrefix-bar-$index"),
                )
                Text(
                    text = labels[index],
                    modifier = Modifier
                        .padding(top = FtReviewModel.EFFORT_BAR_GAP.dp)
                        .height(FtReviewModel.EFFORT_BAR_LABEL_HEIGHT.dp)
                        .testTag("$tagPrefix-label-$index"),
                    style = FtType.natural(9f).copy(lineHeight = 9.sp),
                    color = FtReviewColors.label3,
                )
            }
        }
    }
}

// ── 目标弹窗（保留，表面归 v2） ──────────────────────────────────

@Composable
private fun GoalModal(initial: Double, onDismiss: () -> Unit, onSave: (Double) -> Unit) {
    val targetWeightA11y = stringResource(R.string.review_goal_modal_a11y_input)
    var text by remember {
        mutableStateOf(
            if (initial <= 0.0) {
                ""
            } else if (initial % 1.0 == 0.0) {
                initial.toLong().toString()
            } else {
                initial.toString()
            },
        )
    }

    fun commit() {
        val parsed = text.trim().toDoubleOrNull() ?: return
        onSave(FtReviewModel.clampGoal(parsed))
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(ModalBackdrop)
            .clickableNoRipple(onClick = onDismiss),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier = Modifier
                .widthIn(max = 320.dp)
                .fillMaxWidth()
                .padding(horizontal = 24.dp)
                .clickableNoRipple(onClick = {})
                .clip(RoundedCornerShape(28.dp))
                .background(FtColor.levelFloating)
                .padding(20.dp),
        ) {
            Text(
                text = stringResource(R.string.review_goal_modal_title),
                style = FtType.natural(16f, 700),
                color = FtColor.txtHi,
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 16.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(FtColor.levelBlock)
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                BasicTextField(
                    value = text,
                    onValueChange = { text = it },
                    modifier = Modifier
                        .weight(1f)
                        .semantics { contentDescription = targetWeightA11y },
                    singleLine = true,
                    textStyle = TextStyle(
                        fontFamily = FtType.num,
                        fontSize = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = FtColor.txtHi,
                    ),
                    keyboardOptions = KeyboardOptions(
                        keyboardType = KeyboardType.Decimal,
                        imeAction = ImeAction.Done,
                    ),
                    keyboardActions = KeyboardActions(onDone = { commit() }),
                )
                Text(
                    text = stringResource(R.string.review_unit_kg),
                    style = FtType.natural(13f),
                    color = FtColor.white54,
                )
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 18.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.End),
            ) {
                ModalButton(label = stringResource(R.string.review_goal_modal_cancel), primary = false, onClick = onDismiss)
                ModalButton(label = stringResource(R.string.review_goal_modal_save), primary = true, onClick = { commit() })
            }
        }
    }
}

@Composable
private fun ModalButton(label: String, primary: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .height(40.dp)
            .clip(FtShape.pill)
            .background(if (primary) FtColor.accent else FtColor.glass6)
            .clickableNoRipple(onClick = onClick)
            .padding(horizontal = 16.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            style = FtType.natural(13f, 600),
            color = if (primary) FtColor.onAccent else FtColor.white70,
        )
    }
}

/** 目标弹窗遮罩底 `rgba(4,6,8,.62)`。 */
private val ModalBackdrop = Color(0x9E040608)
