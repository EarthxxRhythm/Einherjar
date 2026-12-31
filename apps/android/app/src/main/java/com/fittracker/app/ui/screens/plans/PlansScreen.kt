package com.fittracker.app.ui.screens.plans

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.fittracker.app.R
import com.fittracker.app.data.service.PresetPlans
import com.fittracker.app.ui.components.FtBackButton
import com.fittracker.app.ui.components.clickableNoRipple
import com.fittracker.app.ui.screens.plangroup.PlanCover
import com.fittracker.app.ui.screens.plangroup.planAudience
import com.fittracker.app.ui.screens.plangroup.planDisplayName
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtType

/**
 * 计划组列表屏（F 大图封面列表卡，F-deep-spec）。
 *
 * 顶栏：返回钮（A 玻璃共享组件，左 16 顶 44）+ 居中标题「计划组」，
 * 首卡 y104。列表卡高 156 圆角 20：封面条 92（同详情渐变公式、无水印，
 * 标题 16.5 bold 在封面条内，当前计划带 accent「当前使用」徽标），
 * 信息区 meta 12 W54（targetAudience）+ 代表动作 11.5 W54，右箭头。
 * 代表动作取前三个训练日的首个动作（与 F 列表图一致）。
 *
 * 导航不变：卡片 → `planGroup?planId=...`，返回走 [onBack]。
 */
@Composable
fun PlansScreen(
    onNavigate: (String) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    vm: PlansViewModel = viewModel(),
) {
    LaunchedEffect(Unit) { vm.load() }

    val groups = remember { ftPlanGroupsFromPresets() }
    val currentPresetId = vm.currentPresetId

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(FtColor.levelPage),
    ) {
        PlansTopBar(onBack = onBack)

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(start = 16.dp, end = 16.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            groups.forEach { group ->
                PlanGroupCard(
                    group = group,
                    isCurrent = group.planId.isNotEmpty() && group.planId == currentPresetId,
                    onClick = { onNavigate("planGroup?planId=${group.planId}") },
                )
            }
        }
    }
}

/** 顶栏高 104：返回钮左 16 顶 44（中心 38,66），标题居中同高。 */
@Composable
private fun PlansTopBar(onBack: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(104.dp),
    ) {
        FtBackButton(
            onClick = onBack,
            modifier = Modifier.offset(x = 16.dp, y = 44.dp),
        )
        Text(
            text = stringResource(R.string.plans_title),
            modifier = Modifier
                .align(Alignment.TopCenter)
                .offset(y = 58.dp),
            style = natural(16f, 700),
            color = Color(0xFFF5F5F5),
        )
    }
}

/** F 列表卡：156 高，封面条 92 + 信息区 64，当前徽标 accent 底深字高 26 圆角 13。 */
@Composable
private fun PlanGroupCard(
    group: FtPlanGroup,
    isCurrent: Boolean,
    onClick: () -> Unit,
) {
    val name = planDisplayName(group.planId, group.name)
    val audience = planAudience(group.planId, group.audience)
    val badgeText = stringResource(R.string.plans_current_badge)
    val description = if (isCurrent) {
        "$name, $audience, $badgeText"
    } else {
        "$name, $audience"
    }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .height(156.dp)
            .clip(RoundedCornerShape(20.dp))
            .background(FtColor.levelCard)
            .semantics {
                contentDescription = description
                role = Role.Button
            }
            .clickableNoRipple(onClick = onClick),
    ) {
        PlanCover(
            coverColor = group.coverColor,
            modifier = Modifier
                .fillMaxWidth()
                .height(92.dp),
            plateScale = 0.42f,
            plateCenterFromRight = 56.dp,
            plateCenterY = 40.dp,
        ) {
            if (isCurrent) {
                Box(
                    modifier = Modifier
                        .offset(x = 20.dp, y = 14.dp)
                        .height(26.dp)
                        .clip(RoundedCornerShape(13.dp))
                        .background(FtColor.accent)
                        .padding(horizontal = 12.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = badgeText,
                        color = FtColor.onAccent,
                        fontSize = 11.sp,
                        lineHeight = 14.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                    )
                }
            }
            Text(
                text = name,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 20.dp, end = 20.dp)
                    .offset(y = 58.dp),
                color = Color(0xFFF5F5F5),
                fontSize = 16.5.sp,
                lineHeight = 21.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(64.dp)
                .padding(start = 20.dp, end = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = audience,
                    color = FtColor.white54,
                    fontSize = 12.sp,
                    lineHeight = 16.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Spacer(modifier = Modifier.height(6.dp))
                Text(
                    text = group.examples,
                    color = FtColor.white54,
                    fontSize = 11.5.sp,
                    lineHeight = 15.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Spacer(modifier = Modifier.width(8.dp))
            ChevronRightIcon(modifier = Modifier.size(20.dp), color = FtColor.white40)
        }
    }
}

// ── 数据 ────────────────────────────────────────────────────────────────────

/** 计划组图标种类（旧版模型保留兼容；F 列表卡改用封面条，不再绘制图标）。 */
enum class FtPlanGroupIcon { Layers, Activity, Target, Dumbbell }

/**
 * 一条计划组。文案字段为已解析字符串，实际数据由 [ftPlanGroupsFromPresets]
 * 从 `PresetPlans` 取；[coverColor] 供 F 封面条渐变公式使用。
 */
data class FtPlanGroup(
    val planId: String,
    val name: String,
    val audience: String,
    val freq: String,
    val days: Int,
    val icon: FtPlanGroupIcon,
    val examples: String,
    val coverColor: String = "#1E88E5",
)

/** 原型静态基线（当前未被引用，保留兼容）。 */
object FtPlanGroups {
    @Composable
    fun all(): List<FtPlanGroup> = listOf(
        FtPlanGroup(
            planId = "preset_upper_lower",
            name = stringResource(R.string.plans_baseline_upper_lower_name),
            audience = stringResource(R.string.plans_baseline_audience_beginner),
            freq = stringResource(R.string.plans_baseline_freq_4days),
            days = 4,
            icon = FtPlanGroupIcon.Layers,
            examples = stringResource(R.string.plans_baseline_upper_lower_examples),
            coverColor = "#43A047",
        ),
        FtPlanGroup(
            planId = "preset_ppl",
            name = stringResource(R.string.plans_baseline_ppl_name),
            audience = stringResource(R.string.plans_baseline_audience_all_levels),
            freq = stringResource(R.string.plans_baseline_freq_3to6days),
            days = 3,
            icon = FtPlanGroupIcon.Activity,
            examples = stringResource(R.string.plans_baseline_ppl_examples),
            coverColor = "#FB8C00",
        ),
        FtPlanGroup(
            planId = "preset_split_4",
            name = stringResource(R.string.plans_baseline_split4_name),
            audience = stringResource(R.string.plans_baseline_audience_advanced),
            freq = stringResource(R.string.plans_baseline_freq_4days),
            days = 4,
            icon = FtPlanGroupIcon.Target,
            examples = stringResource(R.string.plans_baseline_split4_examples),
            coverColor = "#1E88E5",
        ),
        FtPlanGroup(
            planId = "preset_bro_split",
            name = stringResource(R.string.plans_baseline_split5_name),
            audience = stringResource(R.string.plans_baseline_audience_advanced),
            freq = stringResource(R.string.plans_baseline_freq_5days),
            days = 5,
            icon = FtPlanGroupIcon.Dumbbell,
            examples = stringResource(R.string.plans_baseline_split5_examples),
            coverColor = "#E53935",
        ),
    )
}

/**
 * 预置计划 → 计划组卡。代表动作取前三个训练日的首个动作
 * （F 列表图：二「杠铃平板卧推 · 杠铃深蹲 · 引体向上」）。
 */
fun ftPlanGroupsFromPresets(): List<FtPlanGroup> = PresetPlans.ALL.map { plan ->
    FtPlanGroup(
        planId = plan.id,
        name = plan.name,
        audience = plan.targetAudience,
        freq = plan.weeklyFrequency,
        days = plan.days.size,
        icon = when (plan.id) {
            "preset_upper_lower" -> FtPlanGroupIcon.Layers
            "preset_ppl" -> FtPlanGroupIcon.Activity
            "preset_split_4" -> FtPlanGroupIcon.Target
            "preset_bro_split" -> FtPlanGroupIcon.Dumbbell
            else -> FtPlanGroupIcon.Layers
        },
        examples = plan.days.take(3)
            .mapNotNull { day -> day.exercises.firstOrNull()?.name }
            .joinToString(" · "),
        coverColor = plan.coverColor,
    )
}

// ── 图标 ────────────────────────────────────────────────────────────────────

private const val ICON_VIEW = 24f

/** 卡片右箭头：`M9 5l7 7-7 7`。 */
@Composable
private fun ChevronRightIcon(modifier: Modifier = Modifier, color: Color = Color.Unspecified) {
    Canvas(modifier = modifier) {
        val k = size.minDimension / ICON_VIEW
        val p = Path().apply {
            moveTo(9f * k, 5f * k)
            lineTo(16f * k, 12f * k)
            lineTo(9f * k, 19f * k)
        }
        drawPath(p, color, style = Stroke(2f * k, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

// ── 屏内工具 ────────────────────────────────────────────────────────────────

private fun natural(
    size: Float,
    weight: Int = 400,
    family: FontFamily = FtType.cn,
): TextStyle = TextStyle(
    fontFamily = family,
    fontSize = size.sp,
    fontWeight = FontWeight(weight),
    lineHeight = TextUnit.Unspecified,
)
