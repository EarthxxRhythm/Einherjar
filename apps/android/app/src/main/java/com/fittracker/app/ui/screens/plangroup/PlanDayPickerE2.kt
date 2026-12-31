package com.fittracker.app.ui.screens.plangroup

import android.provider.Settings
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.fittracker.app.R
import com.fittracker.app.data.model.PresetPlan
import com.fittracker.app.ui.theme.FtColor
import com.fittracker.app.ui.theme.FtMotion
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * E2 周历大格选择器（F-deep-spec「E2 周历大格选择器」）。
 *
 * 每格只有星期 + 部位：无日期数字、无执行状态、无标记图形。
 * 选中 = 整格 accent 实心、文字转深色；今天未选中时只把星期字转 accent。
 * 休息格不可选；横拖实心块跟手滑动、松手落最近训练格（拖过休息格可穿越、
 * 不可落位）；方向锁定（位移 >10dp 且 |dx| > |dy|×1.2）后才吃横拖，
 * 否则释放给纵向滚动。减动效时实心块 120ms 淡切、无跟手滑动。
 *
 * 几何：格高 80 圆角 16，格间隙 6；边距 m：屏宽 ≥360 时 16，<360 时 6；
 * 列距 pitch=(W−2m)/7，格宽 pitch−6，格在列距槽内居中（热区 pitch×80，
 * 320 宽 pitch=44.0）。
 */

/** 选择器一格：[weekdayIndex] 0=周一…6=周日；[dayIndex] 为训练日序号，null=休息。 */
internal data class FtPickerCell(
    val weekdayIndex: Int,
    val dayIndex: Int?,
    val bodyLabelZh: String,
    val bodyLabelEn: String,
    val occurrence: Int,
    val occurrenceTotal: Int,
) {
    val isRest: Boolean get() = dayIndex == null
}

/** 选择器几何（dp）：边距 / 列距 / 格宽。 */
internal data class FtPickerGeometry(val margin: Float, val pitch: Float, val cellWidth: Float)

internal fun pickerGeometry(screenWidthDp: Float): FtPickerGeometry {
    val margin = if (screenWidthDp >= 360f) 16f else 6f
    val pitch = (screenWidthDp - 2f * margin) / 7f
    return FtPickerGeometry(margin = margin, pitch = pitch, cellWidth = pitch - 6f)
}

/** 剥离 dayLabel 的「周X」前缀（五分化「周一 胸部」→「胸部」），标题不重复星期。 */
internal fun stripWeekdayPrefix(dayLabel: String): String =
    dayLabel.replace(Regex("^周[一二三四五六日]\\s*"), "").trim()

/**
 * 部位短标签（中文，带轮次）：
 * 带 A/B 后缀取首字+字母（上A/下B）；同一训练日一周多次加轮次序号（胸1/胸2）；
 * 其余取首字，部位全名先归一（胸部→胸、手臂→臂）。
 */
internal fun pickerBodyLabelZh(
    dayLabel: String,
    occurrence: Int,
    occurrenceTotal: Int,
): String {
    val stripped = stripWeekdayPrefix(dayLabel)
    val suffix = stripped.lastOrNull()
    if (suffix == 'A' || suffix == 'B') {
        return "${stripped.first()}$suffix"
    }
    val base = when (stripped) {
        "胸部" -> "胸"
        "背部" -> "背"
        "腿部" -> "腿"
        "肩部" -> "肩"
        "手臂" -> "臂"
        else -> stripped.firstOrNull()?.toString() ?: stripped
    }
    return if (occurrenceTotal > 1) "$base$occurrence" else base
}

/**
 * 部位短标签（英文规格）：二 UA/LA/UB/LB；三 Push/Pull/Legs + 轮次；
 * 四 Chest/Back/Legs/Shldr；五 Chest/Back/Legs/Shldr/Arms；休息 Rest。
 * 未知计划回退中文标签。
 */
internal fun pickerBodyLabelEn(
    planId: String,
    dayIndex: Int?,
    occurrence: Int,
    occurrenceTotal: Int,
    fallbackZh: String,
): String {
    if (dayIndex == null) return "Rest"
    val base = when (planId) {
        "preset_upper_lower" -> listOf("UA", "LA", "UB", "LB").getOrNull(dayIndex)
        "preset_ppl" -> listOf("Push", "Pull", "Legs").getOrNull(dayIndex)
        "preset_split_4" -> listOf("Chest", "Back", "Legs", "Shldr").getOrNull(dayIndex)
        "preset_bro_split" -> listOf("Chest", "Back", "Legs", "Shldr", "Arms").getOrNull(dayIndex)
        else -> null
    } ?: return fallbackZh
    return if (occurrenceTotal > 1 && planId == "preset_ppl") "$base$occurrence" else base
}

/**
 * 排期模板 → 7 格（周一…周日）。`dayOfWeek` 周一=1…周六=6、周日=0（兼容 7）；
 * 缺省（null）时按序分配到星期位。同一训练日多格时按星期序编轮次。
 */
internal fun buildPickerCells(plan: PresetPlan): List<FtPickerCell> {
    val dayIndexByWeekday = arrayOfNulls<Int>(7)
    plan.days.forEachIndexed { dayIndex, day ->
        val weekdays = day.dayOfWeek?.map { dow ->
            when (dow) {
                0, 7 -> 6
                in 1..6 -> dow - 1
                else -> -1
            }
        } ?: listOf(dayIndex)
        weekdays.forEach { weekday ->
            if (weekday in 0..6 && dayIndexByWeekday[weekday] == null) {
                dayIndexByWeekday[weekday] = dayIndex
            }
        }
    }
    val totals = dayIndexByWeekday.filterNotNull().groupingBy { it }.eachCount()
    val seen = mutableMapOf<Int, Int>()
    return (0..6).map { weekday ->
        val dayIndex = dayIndexByWeekday[weekday]
        if (dayIndex == null) {
            FtPickerCell(
                weekdayIndex = weekday,
                dayIndex = null,
                bodyLabelZh = "休",
                bodyLabelEn = "Rest",
                occurrence = 0,
                occurrenceTotal = 0,
            )
        } else {
            val occurrence = (seen[dayIndex] ?: 0) + 1
            seen[dayIndex] = occurrence
            val total = totals[dayIndex] ?: 1
            val zh = pickerBodyLabelZh(plan.days[dayIndex].dayLabel, occurrence, total)
            FtPickerCell(
                weekdayIndex = weekday,
                dayIndex = dayIndex,
                bodyLabelZh = zh,
                bodyLabelEn = pickerBodyLabelEn(plan.id, dayIndex, occurrence, total, zh),
                occurrence = occurrence,
                occurrenceTotal = total,
            )
        }
    }
}

/** 默认选中：今天训练选今天；今天休息选下个排期训练日（跨周）。 */
internal fun defaultSelectedWeekday(cells: List<FtPickerCell>, todayWeekdayIndex: Int): Int {
    if (cells.getOrNull(todayWeekdayIndex)?.isRest == false) return todayWeekdayIndex
    for (step in 1..7) {
        val candidate = (todayWeekdayIndex + step) % 7
        if (cells.getOrNull(candidate)?.isRest == false) return candidate
    }
    return todayWeekdayIndex
}

/**
 * 拖选落位：[centerIndex] 为实心块中心所在的格序（可为小数），
 * 落最近训练格——休息格可穿越、不可落位；等距时按拖动方向取舍。
 */
internal fun resolveDropWeekday(
    cells: List<FtPickerCell>,
    centerIndex: Float,
    movingRight: Boolean,
): Int {
    val training = cells.filter { !it.isRest }.map { it.weekdayIndex }
    if (training.isEmpty()) return centerIndex.roundToInt().coerceIn(0, 6)
    val minDistance = training.minOf { abs(it - centerIndex) }
    val nearest = training.filter { abs(it - centerIndex) == minDistance }
    return if (movingRight) nearest.max() else nearest.min()
}

/**
 * 点按落点：按列距槽定位；休息格或已是当前选中格返回 null（无动作）。
 * [currentSelectedWeekday] 必须传手势发生时的最新选中值——曾因 pointerInput
 * 闭包捕获初始选中（周日休息默认周一），选别天后点周一被误判已选中吞掉。
 */
internal fun pickerTapTarget(
    cells: List<FtPickerCell>,
    xDp: Float,
    marginDp: Float,
    pitchDp: Float,
    currentSelectedWeekday: Int,
): Int? {
    if (pitchDp <= 0f) return null
    val weekday = ((xDp - marginDp) / pitchDp).toInt().coerceIn(0, 6)
    val cell = cells.getOrNull(weekday) ?: return null
    if (cell.isRest || weekday == currentSelectedWeekday) return null
    return weekday
}

/** 方向锁定判定：位移 >10dp 且横向占优（|dx| > |dy|×1.2）才锁横拖。 */
internal fun isHorizontalDragLock(dxDp: Float, dyDp: Float): Boolean =
    abs(dxDp) > 10f && abs(dxDp) > abs(dyDp) * 1.2f

private val PickerTrainFill = Color(0xFF1F1F1F)
private val PickerRestFill = Color(0xFF1A1A1A)
private val PickerSelectedWeekday = Color(0xFF143C28)
private val PickerWeekdayMuted = Color(0xFF969696) // W54
private val PickerRestText = Color(0xFF787878) // W40
private val PickerBodyText = Color(0xFFF5F5F5)

@Composable
internal fun PlanDayPickerE2(
    cells: List<FtPickerCell>,
    selectedWeekday: Int,
    todayWeekday: Int,
    onSelectWeekday: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val isEnglish = LocalConfiguration.current.locales[0].language != "zh"
    val context = LocalContext.current
    val density = LocalDensity.current
    // 减动效：系统动画时长缩放为 0（开发者选项/无障碍关闭动画）。
    val reducedMotion = remember(context) {
        Settings.Global.getFloat(
            context.contentResolver,
            Settings.Global.ANIMATOR_DURATION_SCALE,
            1f,
        ) == 0f
    }

    // pointerInput 闭包不随 selectedWeekday 重启，必须经 updatedState 读最新值，
    // 否则选别天后点回初始选中格（周一）会被旧值判为已选中而吞掉。
    val currentSelectedWeekday by rememberUpdatedState(selectedWeekday)
    val currentOnSelectWeekday by rememberUpdatedState(onSelectWeekday)
    var dragging by remember { mutableStateOf(false) }
    var dragCenterDp by remember { mutableFloatStateOf(0f) }
    var movingRight by remember { mutableStateOf(true) }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxWidth()
            .height(80.dp),
    ) {
        val widthDp = maxWidth.value
        val geometry = pickerGeometry(widthDp)
        val pitch = geometry.pitch
        val cellWidth = geometry.cellWidth
        fun cellLeft(weekday: Int): Float =
            geometry.margin + pitch * weekday + (pitch - cellWidth) / 2f
        fun cellCenter(weekday: Int): Float = geometry.margin + pitch * (weekday + 0.5f)

        val dragCenterIndex = if (pitch > 0f) {
            (dragCenterDp - geometry.margin) / pitch - 0.5f
        } else {
            selectedWeekday.toFloat()
        }
        val nearestWeekday = resolveDropWeekday(cells, dragCenterIndex, movingRight)
        val blockWeekday = if (dragging) nearestWeekday else selectedWeekday

        // 实心块位置：常态弹簧滑移/跟手；减动效不跟手、落最近格并 120ms 淡切。
        val blockTargetLeft = if (dragging && !reducedMotion) {
            (dragCenterDp - cellWidth / 2f)
                .coerceIn(cellLeft(0), cellLeft(6))
        } else {
            cellLeft(blockWeekday)
        }
        val blockLeft by animateFloatAsState(
            targetValue = blockTargetLeft,
            animationSpec = when {
                reducedMotion -> tween(0)
                dragging -> spring(
                    FtMotion.SEG_FOLLOW_SPRING_DAMPING,
                    FtMotion.SEG_FOLLOW_SPRING_STIFFNESS,
                )
                else -> spring(
                    FtMotion.SEG_SLIDE_SPRING_DAMPING,
                    FtMotion.SEG_SLIDE_SPRING_STIFFNESS,
                )
            },
            label = "picker-block-x",
        )
        var blockAlpha by remember { mutableFloatStateOf(1f) }
        LaunchedEffect(blockWeekday, reducedMotion) {
            if (reducedMotion && dragging) {
                blockAlpha = 0.35f
                // 淡切：位置已跳到最近格，透明度 120ms 回满。
                val start = System.currentTimeMillis()
                while (System.currentTimeMillis() - start < 120L) {
                    kotlinx.coroutines.delay(16L)
                    val t = (System.currentTimeMillis() - start) / 120f
                    blockAlpha = 0.35f + 0.65f * t.coerceIn(0f, 1f)
                }
                blockAlpha = 1f
            } else {
                blockAlpha = 1f
            }
        }

        Box(
            modifier = Modifier
                .fillMaxSize()
                .pointerInput(cells, widthDp) {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        val downX = with(density) { down.position.x.toDp().value }
                        val downY = with(density) { down.position.y.toDp().value }
                        var locked = false
                        var released = false
                        var lastX = downX
                        dragCenterDp = downX
                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id }
                                ?: break
                            val x = with(density) { change.position.x.toDp().value }
                            val y = with(density) { change.position.y.toDp().value }
                            if (change.pressed) {
                                val dx = x - downX
                                val dy = y - downY
                                if (!locked && !released) {
                                    when {
                                        isHorizontalDragLock(dx, dy) -> {
                                            locked = true
                                            dragging = true
                                        }
                                        // 位移已超 10dp 但纵向占优：释放给纵滚，不再抢手势。
                                        abs(dy) > 10f && abs(dx) <= abs(dy) * 1.2f -> {
                                            released = true
                                        }
                                    }
                                }
                                if (locked) {
                                    change.consume()
                                    if (x != lastX) movingRight = x > lastX
                                    dragCenterDp = x.coerceIn(cellCenter(0), cellCenter(6))
                                }
                                lastX = x
                            } else {
                                if (locked) {
                                    val drop = resolveDropWeekday(
                                        cells,
                                        (dragCenterDp - geometry.margin) / pitch - 0.5f,
                                        movingRight,
                                    )
                                    if (drop != currentSelectedWeekday) {
                                        currentOnSelectWeekday(drop)
                                    }
                                } else if (!released) {
                                    // 点按：按列距槽定位，休息格/当前格无反应。
                                    pickerTapTarget(
                                        cells,
                                        x,
                                        geometry.margin,
                                        pitch,
                                        currentSelectedWeekday,
                                    )?.let { currentOnSelectWeekday(it) }
                                }
                                dragging = false
                                break
                            }
                        }
                        dragging = false
                    }
                },
        ) {
            // 层 1：7 格常底 + 未选中文字（选中格文字由实心块层绘制深色字）。
            cells.forEach { cell ->
                val weekdayLabel = stringResource(weekdayShortRes(cell.weekdayIndex))
                val bodyLabel = if (isEnglish) cell.bodyLabelEn else cell.bodyLabelZh
                val isSelected = cell.weekdayIndex == selectedWeekday && !dragging
                val description = pickerCellDescription(cell, isSelected, todayWeekday)
                Box(
                    modifier = Modifier
                        .offset(x = cellLeft(cell.weekdayIndex).dp)
                        .width(cellWidth.dp)
                        .height(80.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(if (cell.isRest) PickerRestFill else PickerTrainFill)
                        .semantics {
                            contentDescription = description
                            if (cell.isRest) {
                                disabled()
                            } else {
                                role = Role.Button
                                selected = cell.weekdayIndex == selectedWeekday
                                onClick {
                                    onSelectWeekday(cell.weekdayIndex)
                                    true
                                }
                            }
                        },
                ) {
                    if (!isSelected) {
                        PickerCellText(
                            weekdayLabel = weekdayLabel,
                            bodyLabel = bodyLabel,
                            isEnglish = isEnglish,
                            cellWidthDp = cellWidth,
                            weekdayColor = when {
                                cell.weekdayIndex == todayWeekday -> FtColor.accent
                                else -> PickerWeekdayMuted
                            },
                            weekdayBold = cell.weekdayIndex == todayWeekday,
                            bodyColor = if (cell.isRest) PickerRestText else PickerBodyText,
                            bodyBold = !cell.isRest,
                        )
                    }
                }
            }

            // 层 2：accent 实心块（选中/拖动中），块上文字为最近训练格的星期+部位。
            val blockCell = cells.getOrNull(blockWeekday)
            if (blockCell != null && !blockCell.isRest) {
                Box(
                    modifier = Modifier
                        .offset(x = blockLeft.dp)
                        .width(cellWidth.dp)
                        .height(80.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(FtColor.accent.copy(alpha = blockAlpha)),
                ) {
                    PickerCellText(
                        weekdayLabel = stringResource(weekdayShortRes(blockWeekday)),
                        bodyLabel = if (isEnglish) blockCell.bodyLabelEn else blockCell.bodyLabelZh,
                        isEnglish = isEnglish,
                        cellWidthDp = cellWidth,
                        weekdayColor = PickerSelectedWeekday,
                        weekdayBold = true,
                        bodyColor = FtColor.onAccent,
                        bodyBold = true,
                    )
                }
            }
        }
    }
}

/** 格内两行：星期中心 y+23、部位中心 y+55（英文星期 10pt / 部位 13pt 缩至 11 下限）。 */
@Composable
private fun PickerCellText(
    weekdayLabel: String,
    bodyLabel: String,
    isEnglish: Boolean,
    cellWidthDp: Float,
    weekdayColor: Color,
    weekdayBold: Boolean,
    bodyColor: Color,
    bodyBold: Boolean,
) {
    Box(modifier = Modifier.fillMaxSize()) {
        Text(
            text = weekdayLabel,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .offset(y = if (isEnglish) 18.dp else 17.dp),
            color = weekdayColor,
            fontSize = if (isEnglish) 10.sp else 11.sp,
            lineHeight = 13.sp,
            fontWeight = if (weekdayBold) FontWeight.Bold else FontWeight.Normal,
            textAlign = TextAlign.Center,
            maxLines = 1,
        )
        val bodySize = when {
            // 英文 13pt 自动缩至 11 下限（按格宽估算字符宽）
            isEnglish -> {
                val fit = (cellWidthDp - 4f) / (bodyLabel.length.coerceAtLeast(1) * 0.58f)
                fit.coerceIn(11f, 13f).sp
            }
            bodyLabel.length == 1 -> 19.sp
            else -> 15.5.sp
        }
        Text(
            text = bodyLabel,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .offset(y = if (isEnglish) 47.dp else 44.dp),
            color = bodyColor,
            fontSize = bodySize,
            lineHeight = 22.sp,
            fontWeight = if (bodyBold) FontWeight.Bold else FontWeight.Normal,
            textAlign = TextAlign.Center,
            maxLines = 1,
        )
    }
}

private fun weekdayShortRes(weekdayIndex: Int): Int = when (weekdayIndex) {
    0 -> R.string.plangroup_weekday_short_mon
    1 -> R.string.plangroup_weekday_short_tue
    2 -> R.string.plangroup_weekday_short_wed
    3 -> R.string.plangroup_weekday_short_thu
    4 -> R.string.plangroup_weekday_short_fri
    5 -> R.string.plangroup_weekday_short_sat
    else -> R.string.plangroup_weekday_short_sun
}

internal fun weekdayFullRes(weekdayIndex: Int): Int = when (weekdayIndex) {
    0 -> R.string.plangroup_weekday_full_mon
    1 -> R.string.plangroup_weekday_full_tue
    2 -> R.string.plangroup_weekday_full_wed
    3 -> R.string.plangroup_weekday_full_thu
    4 -> R.string.plangroup_weekday_full_fri
    5 -> R.string.plangroup_weekday_full_sat
    else -> R.string.plangroup_weekday_full_sun
}

/** 读屏：训练格「周X 部位全名（轮次）选中/未选中」（今天加「今天」），休息格「周X 休息」不可激活。 */
@Composable
private fun pickerCellDescription(
    cell: FtPickerCell,
    isSelected: Boolean,
    todayWeekday: Int,
): String {
    val weekday = stringResource(weekdayFullRes(cell.weekdayIndex))
    if (cell.isRest) {
        return stringResource(R.string.plangroup_picker_a11y_rest, weekday)
    }
    val body = if (LocalConfiguration.current.locales[0].language != "zh") {
        cell.bodyLabelEn
    } else {
        cell.bodyLabelZh
    }
    val state = stringResource(
        if (isSelected) {
            R.string.plangroup_picker_a11y_selected
        } else {
            R.string.plangroup_picker_a11y_unselected
        },
    )
    val todaySuffix = if (cell.weekdayIndex == todayWeekday) {
        stringResource(R.string.plangroup_picker_a11y_today)
    } else {
        ""
    }
    return stringResource(
        R.string.plangroup_picker_a11y_training,
        weekday,
        body,
        state,
        todaySuffix,
    )
}
