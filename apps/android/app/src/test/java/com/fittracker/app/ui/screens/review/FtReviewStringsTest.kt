package com.fittracker.app.ui.screens.review

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.fittracker.app.R
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * 回顾域文案资源的**逐字真源**断言（一期改造后）。
 *
 * 结构：周/月透镜 → B 周期结论 → D 计划执行 → A 进步叙事 → C 肌群状态
 * → Effort → Weight。卡面不加窗口/meta 解释小字
 * （2026-12-27），只留数据标签与行动引导。旧写死 headline、
 * 三模式、静态 1RM 样例文案已删除；结论句由分句模板拼装，空态为真实空态。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "zh-rCN")
class FtReviewStringsTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()

    @Test
    fun `回顾域文案中文逐字`() {
        val expectations = listOf(
            R.string.review_scale_week to "周",
            R.string.review_scale_month to "月",
            R.string.review_unit_kg to "kg",
            R.string.review_empty_hint to "完成训练并评价强度后显示。",
            R.string.review_muscle_trapezius to "斜方肌",
            R.string.review_muscle_deltoids to "肩",
            R.string.review_muscle_chest to "胸",
            R.string.review_muscle_upper_back to "上背",
            R.string.review_muscle_serratus to "前锯肌",
            R.string.review_muscle_biceps to "二头",
            R.string.review_muscle_triceps to "三头",
            R.string.review_muscle_forearm to "前臂",
            R.string.review_muscle_abs to "腹",
            R.string.review_muscle_obliques to "腹斜肌",
            R.string.review_muscle_lower_back to "下背",
            R.string.review_muscle_gluteal to "臀",
            R.string.review_muscle_quadriceps to "股四头",
            R.string.review_muscle_hamstring to "腘绳肌",
            R.string.review_muscle_adductors to "内收肌",
            R.string.review_muscle_hip_flexors to "髋屈肌",
            R.string.review_muscle_calves to "小腿",
            R.string.review_muscle_tibialis to "胫骨",
            R.string.review_muscle_group_back to "背",
            R.string.review_muscle_group_arms to "手臂",
            R.string.review_muscle_group_legs to "腿",
            R.string.review_muscle_group_core to "核心",
            R.string.review_muscle_ranking_title to "肌群排行",
            R.string.review_muscle_ranking_open to "查看全部 %1\$d 个部位 ›",
            R.string.review_weight_title to "体重与目标",
            R.string.review_weight_foot_current to "当前",
            R.string.review_weight_delta_month to "较上月 %1\$s",
            R.string.review_weight_goal_label to "目标 %1\$s kg",
            R.string.review_weight_goal_empty_label to "设置目标",
            R.string.review_weight_goal_a11y_open to "设置体重目标",
            R.string.review_goal_modal_title to "设置体重目标",
            R.string.review_goal_modal_a11y_input to "目标体重",
            R.string.review_goal_modal_cancel to "取消",
            R.string.review_goal_modal_save to "保存",
            R.string.review_effort_title to "努力程度",
            R.string.review_effort_a11y_scale to "努力程度刻度",
            R.string.review_effort_unit to "%1\$s 平均",
            R.string.review_conclusion_empty to "完成第一次训练后生成周期结论。",
            R.string.review_clause_completion to "完成率 %1\$d%%",
            R.string.review_clause_volume_week to "容量比上周 %1\$s%%",
            R.string.review_clause_volume_month to "容量比上月 %1\$s%%",
            R.string.review_clause_volume_flat_week to "容量与上周持平",
            R.string.review_clause_volume_flat_month to "容量与上月持平",
            R.string.review_clause_neglected to "%1\$s已 %2\$d 天没练",
            R.string.review_clause_separator to "，",
            R.string.review_clause_suffix to "。",
            R.string.review_metric_sessions to "次数",
            R.string.review_metric_duration to "总时长",
            R.string.review_metric_volume to "总容量",
            R.string.review_metric_completion to "完成率",
            R.string.review_value_sessions to "%1\$d 次",
            R.string.review_value_minutes to "%1\$d 分钟",
            R.string.review_value_tons to "%1\$s 吨",
            R.string.review_plan_title to "计划执行",
            R.string.review_plan_no_plan to "启用计划后核对执行。",
            R.string.review_plan_no_schedule to "当前计划未设置训练日。",
            R.string.review_plan_no_elapsed to "计划日还没到。",
            R.string.review_plan_day_done to "%1\$s，计划日，已按计划完成",
            R.string.review_plan_day_off_plan to "%1\$s，计划日，有训练但非本计划",
            R.string.review_plan_day_missed to "%1\$s，计划日，未练",
            R.string.review_plan_day_future to "%1\$s，计划日，未到期",
            R.string.review_plan_day_extra to "%1\$s，非计划日，有训练",
            R.string.review_plan_day_rest to "%1\$s，非计划日，无训练",
            R.string.review_progress_title to "进步叙事",
            R.string.review_pr_e1rm to "e1RM 突破",
            R.string.review_pr_max_weight to "最大重量突破",
            R.string.review_pr_both_detail to "e1RM %1\$s（原 %2\$s）· 最大重量 %3\$s（原 %4\$s）",
            R.string.review_pr_empty to "还没有新的个人纪录。",
            R.string.review_milestone to "累计 %1\$s 吨 · %2\$d 次训练 · 总次数 %3\$d 次",
            R.string.review_date_md to "%1\$d月%2\$d日",
            R.string.review_muscle_title to "肌群状态",
            R.string.review_muscle_legend_fresh to "≤2天",
            R.string.review_muscle_legend_3_6 to "3–6天",
            R.string.review_muscle_legend_7_13 to "7–13天",
            R.string.review_muscle_legend_14 to "14天+",
            R.string.review_muscle_never to "未练过",
            R.string.review_muscle_days_ago to "%1\$d 天没练",
            R.string.review_muscle_today to "今天练过",
            R.string.review_muscle_yesterday to "昨天练过",
            R.string.review_muscle_weighted_sets to "%1\$s 组",
            R.string.review_muscle_neglected_title to "欠练 Top 3",
            R.string.review_muscle_empty to "完成训练后显示肌群状态。",
        )

        expectations.forEach { (id, expected) ->
            assertEquals("资源 id=$id 与中文真源不一致", expected, context.getString(id))
        }
        assertEquals("资源条数（zh）", 86, expectations.size)
    }

    /** 带参模板的插值结果（结论分句与各卡数值）。 */
    @Test
    fun `回顾域带参模板插值逐字`() {
        assertEquals("完成率 86%", context.getString(R.string.review_clause_completion, 86))
        assertEquals("容量比上周 +12%", context.getString(R.string.review_clause_volume_week, "+12"))
        assertEquals("背已 9 天没练", context.getString(R.string.review_clause_neglected, "背", 9))
        assertEquals(
            "e1RM 86.7 kg（原 80 kg）· 最大重量 65 kg（原 60 kg）",
            context.getString(R.string.review_pr_both_detail, "86.7 kg", "80 kg", "65 kg", "60 kg"),
        )
        assertEquals(
            "累计 12.4 吨 · 20 次训练 · 总次数 800 次",
            context.getString(R.string.review_milestone, "12.4", 20, 800),
        )
        assertEquals("9 天没练", context.getString(R.string.review_muscle_days_ago, 9))
        assertEquals("较上月 -0.8 kg", context.getString(R.string.review_weight_delta_month, "-0.8 kg"))
        assertEquals("目标 68 kg", context.getString(R.string.review_weight_goal_label, "68"))
        assertEquals("RIR 平均", context.getString(R.string.review_effort_unit, "RIR"))
    }

    /** English 资源生效（`values-en/strings_review.xml`）。 */
    @Test
    @Config(sdk = [34], qualifiers = "en-rUS")
    fun `英文资源在 en 区域生效`() {
        assertEquals("Week", context.getString(R.string.review_scale_week))
        assertEquals("Plan adherence", context.getString(R.string.review_plan_title))
        assertEquals("Muscle status", context.getString(R.string.review_muscle_title))
        assertEquals("completion 86%", context.getString(R.string.review_clause_completion, 86))
        assertEquals("Chest", context.getString(R.string.review_muscle_chest))
        assertEquals("Back", context.getString(R.string.review_muscle_group_back))
        assertEquals("Arms", context.getString(R.string.review_muscle_group_arms))
        assertEquals("Legs", context.getString(R.string.review_muscle_group_legs))
        assertEquals("Core", context.getString(R.string.review_muscle_group_core))
        assertEquals(
            "Complete a workout and rate its effort to see data.",
            context.getString(R.string.review_empty_hint),
        )
    }
}
