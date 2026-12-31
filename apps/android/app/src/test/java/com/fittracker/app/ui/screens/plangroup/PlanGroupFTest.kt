package com.fittracker.app.ui.screens.plangroup

import androidx.compose.ui.graphics.Color
import com.fittracker.app.data.model.ExerciseContent
import com.fittracker.app.data.model.PresetPlan
import com.fittracker.app.data.service.PresetPlans
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * F 封面 + E2 选择器纯函数契约（F-deep-spec 数值逐项锁定）。
 */
class PlanGroupFTest {

    private fun content(id: String, nameZh: String): ExerciseContent = ExerciseContent(
        exerciseId = id,
        nameZh = nameZh,
        nameEn = "",
        aliases = emptyList(),
        primaryMuscleIds = emptyList(),
        secondaryMuscleIds = emptyList(),
        equipmentIds = emptyList(),
        difficulty = "",
        goalTags = emptyList(),
        videoUrl = "",
        coverUrl = "",
        coverSourceLabel = "",
        videoSourceLabel = "",
        mediaLicenseText = "",
        steps = emptyList(),
        cues = emptyList(),
        commonMistakes = emptyList(),
        safetyNotes = emptyList(),
        alternativeExerciseIds = emptyList(),
        contentVersion = 1,
    )

    @Test
    fun `封面色 mix 公式与规格对比度表一致`() {
        // 四分化 #1E88E5：top .68 / mid .80 / bot .88
        val colors = coverColors("#1E88E5")
        assertEquals(Color(0xFF143653), colors.top)
        assertEquals(Color(0xFF12273A), colors.mid)
        assertEquals(Color(0xFF111E29), colors.bot)
        // 二分化 #43A047 / 三分化 #FB8C00 / 五分化 #E53935 的 bot
        assertEquals(Color(0xFF152016), coverColors("#43A047").bot)
        assertEquals(Color(0xFF2B1E0D), coverColors("#FB8C00").bot)
        assertEquals(Color(0xFF291414), coverColors("#E53935").bot)
        // 坏数据回退中性深灰，不画亮色块
        assertEquals(Color(0xFF1F1F1F), mixCoverColor("not-a-color", 0.68f))
    }

    @Test
    fun `小高度封面降级`() {
        assertEquals(292f, coverHeightForScreen(860f), 0f)
        assertEquals(292f, coverHeightForScreen(701f), 0f)
        assertEquals(232f, coverHeightForScreen(700f), 0f)
        assertEquals(232f, coverHeightForScreen(641f), 0f)
        assertEquals(200f, coverHeightForScreen(640f), 0f)
    }

    @Test
    fun `选择器几何 pitch 与边距`() {
        val wide = pickerGeometry(414f)
        assertEquals(16f, wide.margin, 0f)
        assertEquals(54.571f, wide.pitch, 0.01f)
        assertEquals(48.571f, wide.cellWidth, 0.01f)
        // 320 窄屏：边距 6，pitch 恰 44.0，格宽 38
        val narrow = pickerGeometry(320f)
        assertEquals(6f, narrow.margin, 0f)
        assertEquals(44f, narrow.pitch, 0f)
        assertEquals(38f, narrow.cellWidth, 0f)
        // 360 临界走宽边距
        assertEquals(16f, pickerGeometry(360f).margin, 0f)
        assertEquals(6f, pickerGeometry(359f).margin, 0f)
    }

    @Test
    fun `部位轮次标签四套计划`() {
        fun labels(planId: String): List<String> {
            val plan = PresetPlans.ALL.first { it.id == planId }
            return buildPickerCells(plan).map { it.bodyLabelZh }
        }
        assertEquals(listOf("上A", "下A", "休", "上B", "下B", "休", "休"), labels("preset_upper_lower"))
        assertEquals(listOf("胸1", "背1", "腿1", "胸2", "背2", "腿2", "休"), labels("preset_ppl"))
        assertEquals(listOf("胸", "背", "休", "腿", "肩", "休", "休"), labels("preset_split_4"))
        assertEquals(listOf("胸", "背", "腿", "肩", "臂", "休", "休"), labels("preset_bro_split"))
    }

    @Test
    fun `部位英文标签规格`() {
        fun labels(planId: String): List<String> {
            val plan = PresetPlans.ALL.first { it.id == planId }
            return buildPickerCells(plan).map { it.bodyLabelEn }
        }
        assertEquals(
            listOf("UA", "LA", "Rest", "UB", "LB", "Rest", "Rest"),
            labels("preset_upper_lower"),
        )
        assertEquals(
            listOf("Push1", "Pull1", "Legs1", "Push2", "Pull2", "Legs2", "Rest"),
            labels("preset_ppl"),
        )
        assertEquals(
            listOf("Chest", "Back", "Rest", "Legs", "Shldr", "Rest", "Rest"),
            labels("preset_split_4"),
        )
        assertEquals(
            listOf("Chest", "Back", "Legs", "Shldr", "Arms", "Rest", "Rest"),
            labels("preset_bro_split"),
        )
    }

    @Test
    fun `剥离星期前缀`() {
        assertEquals("胸部", stripWeekdayPrefix("周一 胸部"))
        assertEquals("手臂", stripWeekdayPrefix("周五 手臂"))
        assertEquals("胸 + 三头", stripWeekdayPrefix("胸 + 三头"))
    }

    @Test
    fun `默认选中今天训练选今天休息选下个训练日`() {
        val four = buildPickerCells(PresetPlans.ALL.first { it.id == "preset_split_4" })
        // 周四（3）训练 → 选周四；周三（2）休息 → 选周四；周日（6）休息 → 跨周选周一
        assertEquals(3, defaultSelectedWeekday(four, 3))
        assertEquals(3, defaultSelectedWeekday(four, 2))
        assertEquals(0, defaultSelectedWeekday(four, 6))
        assertEquals(0, defaultSelectedWeekday(four, 5))
    }

    @Test
    fun `拖选落位休息格可穿越不可落位`() {
        val four = buildPickerCells(PresetPlans.ALL.first { it.id == "preset_split_4" })
        // 停在周三休息格中心（2.0）：等距，按拖动方向取周二/周四，永不落休息格
        assertEquals(3, resolveDropWeekday(four, 2.0f, movingRight = true))
        assertEquals(1, resolveDropWeekday(four, 2.0f, movingRight = false))
        // 偏向一侧落最近训练格
        assertEquals(1, resolveDropWeekday(four, 1.8f, movingRight = true))
        assertEquals(3, resolveDropWeekday(four, 2.2f, movingRight = false))
        // 越界钳到首尾训练格
        assertEquals(0, resolveDropWeekday(four, -1f, movingRight = false))
        assertEquals(4, resolveDropWeekday(four, 9f, movingRight = true))
    }

    @Test
    fun `点按选别天后可点回周一`() {
        val four = buildPickerCells(PresetPlans.ALL.first { it.id == "preset_split_4" })
        val geometry = pickerGeometry(414f)
        val mondayCenter = geometry.margin + geometry.pitch * 0.5f
        // 回归：初始默认周一、已改选周五（4）后，点周一必须选中周一，
        // 不能按初始选中值误判已选中。左缘热区同样落周一。
        assertEquals(
            0,
            pickerTapTarget(four, mondayCenter, geometry.margin, geometry.pitch, 4),
        )
        assertEquals(
            0,
            pickerTapTarget(four, geometry.margin + 1f, geometry.margin, geometry.pitch, 4),
        )
        // 当前就是周一时点周一无动作；休息格（周三）无动作
        assertNull(pickerTapTarget(four, mondayCenter, geometry.margin, geometry.pitch, 0))
        val wednesdayCenter = geometry.margin + geometry.pitch * 2.5f
        assertNull(pickerTapTarget(four, wednesdayCenter, geometry.margin, geometry.pitch, 0))
    }

    @Test
    fun `方向锁定阈值`() {
        assertTrue(isHorizontalDragLock(20f, 10f))
        assertFalse(isHorizontalDragLock(10f, 0f))
        assertFalse(isHorizontalDragLock(12f, 11f))
        assertFalse(isHorizontalDragLock(5f, 30f))
    }

    @Test
    fun `别名映射只补同义项未补项不解析`() {
        val contents = listOf(content("ex_barbell_squat", "杠铃深蹲"))
        assertEquals(
            "ex_barbell_bench_press",
            PlanExerciseAlias.resolve("杠铃平板卧推", contents),
        )
        assertEquals("ex_barbell_squat", PlanExerciseAlias.resolve("杠铃深蹲", contents))
        // 2026-12-27 内容库补齐 9 条后未补清单清零
        assertEquals(10, PlanExerciseAlias.ALIASES.size)
        assertEquals(0, PlanExerciseAlias.UNRESOLVED.size)
    }

    @Test
    fun `整表可点门槛任一未解析整表静态`() {
        val contents = listOf(content("ex_barbell_squat", "杠铃深蹲"))
        assertTrue(
            PlanExerciseAlias.allResolvable(listOf("杠铃深蹲", "提踵"), contents),
        )
        // 内容库补齐后保加利亚蹲经条目 aliases 解析（contents 含该条目时）
        val withBulgarian = contents + content("ex_bulgarian_split_squat", "保加利亚分腿蹲")
            .copy(aliases = listOf("保加利亚蹲"))
        assertTrue(
            PlanExerciseAlias.allResolvable(listOf("杠铃深蹲", "保加利亚蹲"), withBulgarian),
        )
        assertFalse(
            PlanExerciseAlias.allResolvable(listOf("杠铃深蹲", "不存在的动作"), contents),
        )
        assertFalse(PlanExerciseAlias.allResolvable(emptyList(), contents))
    }

    @Test
    fun `四套计划恒七格训练休息数`() {
        fun counts(plan: PresetPlan): Pair<Int, Int> {
            val cells = buildPickerCells(plan)
            assertEquals(7, cells.size)
            return cells.count { !it.isRest } to cells.count { it.isRest }
        }
        val byId = PresetPlans.ALL.associateBy { it.id }
        assertEquals(4 to 3, counts(byId.getValue("preset_upper_lower")))
        assertEquals(6 to 1, counts(byId.getValue("preset_ppl")))
        assertEquals(4 to 3, counts(byId.getValue("preset_split_4")))
        assertEquals(5 to 2, counts(byId.getValue("preset_bro_split")))
    }
}
