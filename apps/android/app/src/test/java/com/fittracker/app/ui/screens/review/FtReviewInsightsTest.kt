package com.fittracker.app.ui.screens.review

import com.fittracker.app.data.model.TrainingDay
import com.fittracker.app.data.model.UserPlan
import com.fittracker.app.data.model.WorkoutSession
import com.fittracker.app.data.model.WorkoutSet
import com.fittracker.app.data.service.WeekStart
import java.util.Calendar
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 回顾页一期新聚合的契约测试：结论句生成（含缺失分句）、完成率降级、
 * 计划执行周/月（打勾只认本计划会话、绿点不算完成、未到期不进分母）、
 * PR 事件提取（both 双突破）、粗肌群欠练排序。
 * 透镜管辖 B/D：D 周 7 格 / 月全部日期格。
 *
 * 日期基准：2026-06-08 周一、06-10 周三、06-01 上周一。
 */
class FtReviewInsightsTest {

    // ── 完成率：notes 写入核实后的降级口径 ─────────────────────────

    @Test
    fun `完成率只统计可解析目标组数的会话`() {
        val eligible = session(day(2026, 6, 8), notes = "completed_sets=8;target_sets=10")
        val missing = session(day(2026, 6, 9), notes = "")
        val zeroTarget = session(day(2026, 6, 9), notes = "completed_sets=0;target_sets=0")
        // 缺失/零目标整场排除，绝不回落成 100%。
        assertEquals(80, FtReviewInsights.completionRate(listOf(eligible, missing, zeroTarget)))
        assertNull(FtReviewInsights.completionRate(listOf(missing, zeroTarget)))
        assertNull(FtReviewInsights.completionRate(emptyList()))
    }

    @Test
    fun `完成率完成组数缺失时按真实工作组数且夹上限`() {
        val noCompleted = session(
            day(2026, 6, 8),
            notes = "target_sets=4",
            sets = listOf(set("ex", 60.0, 10), set("ex", 60.0, 10), set("ex", 20.0, 10, warmup = true)),
        )
        assertEquals(50, FtReviewInsights.completionRate(listOf(noCompleted)))
        val over = session(day(2026, 6, 8), notes = "completed_sets=12;target_sets=10")
        assertEquals(100, FtReviewInsights.completionRate(listOf(over)))
    }

    @Test
    fun `notes解析缺失空值不可解析均为null`() {
        assertEquals(12, FtReviewInsights.parseNotesInt("completed_sets=9;target_sets=12", "target_sets="))
        assertNull(FtReviewInsights.parseNotesInt("completed_sets=9", "target_sets="))
        assertNull(FtReviewInsights.parseNotesInt("target_sets=;completed_sets=1", "target_sets="))
        assertNull(FtReviewInsights.parseNotesInt("target_sets=abc", "target_sets="))
        assertNull(FtReviewInsights.parseNotesInt("", "target_sets="))
    }

    // ── B 结论句生成与缺失分句 ────────────────────────────────────

    @Test
    fun `结论句三段齐全按序拼装`() {
        val conclusion = PeriodConclusion(
            sessionCount = 3,
            durationSeconds = 5400,
            volumeKgReps = 12400.0,
            completionRate = 86,
            volumeChangePercent = 12,
            neglectedMuscleId = "muscle_back",
            neglectedDays = 9,
        )
        assertEquals(
            listOf(
                ConclusionClause.Completion(86),
                ConclusionClause.VolumeChange(12),
                ConclusionClause.Neglected("muscle_back", 9),
            ),
            conclusion.clauses(),
        )
        val text = FtReviewInsights.conclusionText(conclusion, render = { clause ->
            when (clause) {
                is ConclusionClause.Completion -> "完成率 ${clause.ratePercent}%"
                is ConclusionClause.VolumeChange -> "容量比上周 +${clause.percent}%"
                is ConclusionClause.Neglected -> "背已 ${clause.daysSince} 天没练"
            }
        })
        assertEquals("完成率 86%，容量比上周 +12%，背已 9 天没练。", text)
    }

    @Test
    fun `结论句缺失分句逐段省略全缺失为空`() {
        val onlyNeglected = PeriodConclusion(0, 0, 0.0, null, null, "muscle_chest", 5)
        assertEquals(
            listOf(ConclusionClause.Neglected("muscle_chest", 5)),
            onlyNeglected.clauses(),
        )
        val empty = PeriodConclusion(0, 0, 0.0, null, null, null, null)
        assertTrue(empty.clauses().isEmpty())
        assertNull(FtReviewInsights.conclusionText(empty, render = { "x" }))
    }

    @Test
    fun `周期结论周口径含容量环比与四指标`() {
        val now = day(2026, 6, 10) + 12 * 3600_000L // 周三中午
        val lastWeek = session(
            day(2026, 6, 2),
            durationSeconds = 1800,
            notes = "completed_sets=10;target_sets=10",
            sets = listOf(set("ex", 50.0, 10)), // 500
        )
        val thisWeek = session(
            day(2026, 6, 8),
            durationSeconds = 3600,
            notes = "completed_sets=8;target_sets=10",
            sets = listOf(set("ex", 55.0, 10), set("ex", 20.0, 10, warmup = true)), // 550，热身不计
        )
        val states = listOf(
            MuscleGroupState("muscle_back", daysSince = 9, weightedSets28 = 2.0, level = 2),
            MuscleGroupState("muscle_chest", daysSince = 1, weightedSets28 = 6.0, level = 4),
            MuscleGroupState("muscle_legs", daysSince = null, weightedSets28 = 0.0, level = 0),
        )
        val conclusion = FtReviewInsights.periodConclusion(
            listOf(lastWeek, thisWeek), now, WeekStart.MONDAY, isMonth = false, states,
        )
        assertEquals(1, conclusion.sessionCount)
        assertEquals(3600, conclusion.durationSeconds)
        assertEquals(550.0, conclusion.volumeKgReps, 1e-6)
        assertEquals(80, conclusion.completionRate)
        assertEquals(10, conclusion.volumeChangePercent) // 550 vs 500 = +10%
        // 欠练按粗肌群取已练过最久者；从未练过的腿不进结论句，昨天练的胸不算欠练。
        assertEquals("muscle_back", conclusion.neglectedMuscleId)
        assertEquals(9, conclusion.neglectedDays)
    }

    @Test
    fun `周期结论无上周期基线时省略容量分句月口径窗口正确`() {
        val now = day(2026, 6, 10)
        val may = session(day(2026, 5, 20), sets = listOf(set("ex", 50.0, 10)))
        val june = session(
            day(2026, 6, 3),
            notes = "completed_sets=5;target_sets=5",
            sets = listOf(set("ex", 50.0, 10)),
        )
        val month = FtReviewInsights.periodConclusion(
            listOf(may, june), now, WeekStart.MONDAY, isMonth = true, emptyList(),
        )
        assertEquals(1, month.sessionCount)
        assertEquals(0, month.volumeChangePercent) // 6月 500 vs 5月 500 持平

        // 本周（6/8 起）一场、上周无基线：容量分句省略，完成率照常算。
        val thisWeek = session(
            day(2026, 6, 9),
            notes = "completed_sets=5;target_sets=5",
            sets = listOf(set("ex", 50.0, 10)),
        )
        val weekOnly = FtReviewInsights.periodConclusion(
            listOf(thisWeek), now, WeekStart.MONDAY, isMonth = false, emptyList(),
        )
        assertNull(weekOnly.volumeChangePercent) // 上周无基线
        assertEquals(100, weekOnly.completionRate)
    }

    // ── D 计划执行 ────────────────────────────────────────────────

    @Test
    fun `计划执行周一至周日七格与已到计划日完成率`() {
        val now = day(2026, 6, 10) + 12 * 3600_000L // 周三
        val plan = plan(
            days = listOf(
                TrainingDay("推", emptyList(), dayOfWeek = listOf(1)), // 周一
                TrainingDay("拉", emptyList(), dayOfWeek = listOf(3)), // 周三
                TrainingDay("腿", emptyList(), dayOfWeek = listOf(5)), // 周五
            ),
        )
        val sessions = listOf(
            session(day(2026, 6, 8)), // 周一计划日本计划会话（打勾）
            session(day(2026, 6, 9), planId = "free"), // 周二非计划日训练（绿点）
            session(day(2026, 6, 10), planId = "free"), // 周三计划日练了非本计划（绿点）
        )
        val summary = FtReviewInsights.planWeek(sessions, plan, now)
        assertEquals(7, summary.days.size)
        assertTrue(summary.hasPlan)
        assertTrue(summary.hasSchedule)
        // 分母 = 已到期计划日（周一+周三），分子 = 打勾数 1 → 50%；
        // 周三绿点不算计划完成，周五未到期不进分母。
        assertEquals(2, summary.plannedElapsed)
        assertEquals(1, summary.completedPlanned)
        assertEquals(50, summary.completionRate)
        val monday = summary.days[0]
        assertEquals(PlanDayState.DONE, monday.state)
        assertTrue(monday.isPlanned && monday.hasSession && monday.hasPlanSession)
        val tuesday = summary.days[1]
        assertEquals(PlanDayState.EXTRA, tuesday.state)
        assertTrue(!tuesday.isPlanned && tuesday.hasSession && !tuesday.hasPlanSession)
        val wednesday = summary.days[2]
        assertEquals(PlanDayState.TRAINED_OFF_PLAN, wednesday.state)
        assertTrue(wednesday.isPlanned && wednesday.hasSession && !wednesday.hasPlanSession && wednesday.isToday)
        val friday = summary.days[4]
        assertEquals(PlanDayState.PLANNED_FUTURE, friday.state)
        assertTrue(friday.isPlanned && friday.isFuture)
        val sunday = summary.days[6]
        assertEquals(PlanDayState.REST, sunday.state)
        assertTrue(!sunday.isPlanned && !sunday.hasSession)
    }

    @Test
    fun `计划执行预置等价id打勾到期未练灰空planId不打勾`() {
        val now = day(2026, 6, 10) // 周三
        val plan = plan(
            days = listOf(
                TrainingDay("推", emptyList(), dayOfWeek = listOf(1)), // 周一
                TrainingDay("拉", emptyList(), dayOfWeek = listOf(2)), // 周二
                TrainingDay("腿", emptyList(), dayOfWeek = listOf(3)), // 周三
            ),
        )
        val sessions = listOf(
            session(day(2026, 6, 8), planId = "preset_push_pull"), // 按预置 id 落盘的旧会话
            session(day(2026, 6, 10), planId = ""), // 自由训练空 planId
        )
        val summary = FtReviewInsights.planWeek(
            sessions, plan, now,
            planIds = setOf("user_plan_1", "preset_push_pull"),
        )
        assertEquals(PlanDayState.DONE, summary.days[0].state) // 预置等价 id 打勾
        assertEquals(PlanDayState.MISSED, summary.days[1].state) // 到期未练灰
        assertEquals(PlanDayState.TRAINED_OFF_PLAN, summary.days[2].state) // 空 id 不打勾
        assertEquals(3, summary.plannedElapsed)
        assertEquals(1, summary.completedPlanned)
        assertEquals(33, summary.completionRate)
        // 不传等价集时默认只认计划自身 id，预置 id 会话只算绿点。
        val noEquivalence = FtReviewInsights.planWeek(sessions, plan, now)
        assertEquals(PlanDayState.TRAINED_OFF_PLAN, noEquivalence.days[0].state)
        assertEquals(0, noEquivalence.completedPlanned)
    }

    @Test
    fun `计划执行无计划与标签兜底与启用日循环`() {
        val now = day(2026, 6, 10)
        val noPlan = FtReviewInsights.planWeek(listOf(session(day(2026, 6, 8))), null, now)
        assertTrue(!noPlan.hasPlan)
        assertNull(noPlan.completionRate)
        assertTrue(noPlan.days[0].hasSession) // 无计划仍显示真实训练点

        val labelPlan = plan(days = listOf(TrainingDay("周一推", emptyList(), dayOfWeek = null)))
        assertEquals(setOf(1), FtReviewInsights.plannedJsDaysOf(labelPlan))

        val cyclePlan = plan(
            days = listOf(TrainingDay("A", emptyList()), TrainingDay("B", emptyList())),
            enabledAt = day(2026, 6, 1),
        )
        val cycle = FtReviewInsights.planWeek(emptyList(), cyclePlan, now)
        assertTrue(cycle.hasSchedule)
        assertTrue(cycle.days.all { it.isPlanned }) // 无星期信息按启用日循环，每日训练日
    }

    @Test
    fun `计划执行月模式本月全部日期格与已到期分母绿点不算完成`() {
        val now = day(2026, 6, 10) + 12 * 3600_000L // 周三；2026-06-01 为周一，6 月 30 天
        val plan = plan(
            days = listOf(
                TrainingDay("推", emptyList(), dayOfWeek = listOf(1)), // 周一
                TrainingDay("拉", emptyList(), dayOfWeek = listOf(3)), // 周三
                TrainingDay("腿", emptyList(), dayOfWeek = listOf(5)), // 周五
            ),
        )
        val sessions = listOf(
            session(day(2026, 6, 1)), // 周一计划日本计划（打勾）
            session(day(2026, 6, 2), planId = "free"), // 周二非计划日训练（绿点）
            session(day(2026, 6, 3), planId = "free"), // 周三计划日练了非本计划（绿点，不算完成）
            session(day(2026, 6, 5)), // 周五计划日本计划（打勾）
            // 6/8 周一计划日未练（灰）
            session(day(2026, 6, 10)), // 周三计划日本计划（打勾）
        )
        val summary = FtReviewInsights.planMonth(sessions, plan, now)
        assertEquals(30, summary.days.size) // 本月全部日期格
        assertEquals(1, summary.days[0].jsDayOfWeek) // 6/1 周一
        // 分母 = 本月已到期计划日（6/1、3、5、8、10 共 5），分子 = 打勾 3 → 60%；
        // 6/3 绿点不算计划完成，6/12 起未到期计划日不进分母。
        assertEquals(5, summary.plannedElapsed)
        assertEquals(3, summary.completedPlanned)
        assertEquals(60, summary.completionRate)
        assertEquals(PlanDayState.DONE, summary.days[0].state) // 6/1
        assertEquals(PlanDayState.EXTRA, summary.days[1].state) // 6/2
        assertEquals(PlanDayState.TRAINED_OFF_PLAN, summary.days[2].state) // 6/3
        assertEquals(PlanDayState.MISSED, summary.days[7].state) // 6/8
        assertEquals(PlanDayState.DONE, summary.days[9].state) // 6/10 今天
        assertTrue(summary.days[9].isToday)
        assertEquals(PlanDayState.PLANNED_FUTURE, summary.days[11].state) // 6/12 周五未到期
        assertTrue(summary.days[11].isPlanned && summary.days[11].isFuture)
        assertEquals(PlanDayState.REST, summary.days[29].state) // 6/30 周二非计划日无训练
    }

    @Test
    fun `计划执行月模式未到期不进分母与月天数`() {
        // 6/1 周一，计划只有周五：本月已到期计划日为 0，完成率为空（不假造）。
        val fridayPlan = plan(days = listOf(TrainingDay("腿", emptyList(), dayOfWeek = listOf(5))))
        val summary = FtReviewInsights.planMonth(emptyList(), fridayPlan, day(2026, 6, 1))
        assertEquals(30, summary.days.size)
        assertEquals(0, summary.plannedElapsed)
        assertEquals(0, summary.completedPlanned)
        assertNull(summary.completionRate)
        assertEquals(PlanDayState.PLANNED_FUTURE, summary.days[4].state) // 6/5 周五

        // 月天数随自然月：2026-02 共 28 天；无计划仍给全部日期格与真实训练点。
        val feb = FtReviewInsights.planMonth(
            listOf(session(day(2026, 2, 3))), null, day(2026, 2, 10),
        )
        assertEquals(28, feb.days.size)
        assertTrue(!feb.hasPlan)
        assertNull(feb.completionRate)
        assertTrue(feb.days[2].hasSession)
    }

    // ── A PR 事件提取 ─────────────────────────────────────────────

    @Test
    fun `PR首次出现只建基线突破才生成事件`() {
        val now = day(2026, 6, 10)
        val baseline = session(day(2026, 5, 1), sets = listOf(set("bench", 60.0, 10))) // e1RM 80
        // e1RM 单项突破：55×15 → e1RM 82.5，最大重量未破。
        val e1rmOnly = session(day(2026, 6, 1), sets = listOf(set("bench", 55.0, 15)))
        val events = FtReviewInsights.prEvents(listOf(baseline, e1rmOnly), now, nameOf = { "卧推" })
        assertEquals(1, events.size)
        assertEquals(PrType.E1RM, events[0].type)
        assertEquals(82.5, events[0].valueKg, 0.01)
        assertEquals(80.0, events[0].previousE1rmKg, 0.01)
        assertEquals("卧推", events[0].exerciseName)
        // 只有基线时无事件（新用户不刷屏）。
        assertTrue(FtReviewInsights.prEvents(listOf(baseline), now, nameOf = { it }).isEmpty())
    }

    @Test
    fun `PR同场双突破记both两值带原值`() {
        val now = day(2026, 6, 10)
        val baseline = session(day(2026, 5, 1), sets = listOf(set("bench", 60.0, 10))) // e1RM 80，最大重量 60
        val breakthrough = session(day(2026, 6, 1), sets = listOf(set("bench", 65.0, 10))) // e1RM 86.67，最大重量 65
        val events = FtReviewInsights.prEvents(listOf(baseline, breakthrough), now, nameOf = { "卧推" })
        assertEquals(1, events.size) // 双突破只记一条，不拆两条
        assertEquals(PrType.BOTH, events[0].type)
        assertEquals(86.67, events[0].e1rmKg, 0.01)
        assertEquals(80.0, events[0].previousE1rmKg, 0.01)
        assertEquals(65.0, events[0].maxWeightKg, 1e-6)
        assertEquals(60.0, events[0].previousMaxWeightKg, 1e-6)
        assertEquals(86.67, events[0].valueKg, 0.01) // 主展示值取 e1RM
    }

    @Test
    fun `PR最大重量突破与热身排除与九十天窗口`() {
        val now = day(2026, 6, 10)
        val old = session(day(2026, 1, 5), sets = listOf(set("deadlift", 100.0, 5))) // e1RM 116.67
        val oldBreak = session(day(2026, 1, 20), sets = listOf(set("deadlift", 110.0, 5))) // 窗口外突破
        val weightBreak = session(
            day(2026, 6, 5),
            sets = listOf(
                set("deadlift", 130.0, 1, warmup = true), // 热身不计
                set("deadlift", 120.0, 1), // 重量突破，e1RM 124 > 128.33? 否：124 < 128.33
            ),
        )
        val events = FtReviewInsights.prEvents(listOf(old, oldBreak, weightBreak), now, nameOf = { it })
        assertEquals(1, events.size)
        assertEquals(PrType.MAX_WEIGHT, events[0].type)
        assertEquals(120.0, events[0].valueKg, 1e-6)
        assertEquals(110.0, events[0].previousMaxWeightKg, 1e-6)
    }

    @Test
    fun `PR事件最新在前且最多五条里程碑累计`() {
        val now = day(2026, 6, 10)
        val sessions = mutableListOf<WorkoutSession>()
        for (i in 0 until 7) {
            sessions += session(day(2026, 4, 1), sets = listOf(set("ex$i", 50.0, 10)))
            sessions += session(day(2026, 6, 1 + i), sets = listOf(set("ex$i", 60.0, 10)))
        }
        val events = FtReviewInsights.prEvents(sessions, now, nameOf = { it })
        assertEquals(5, events.size)
        assertEquals(day(2026, 6, 7), events[0].dateMillis)

        val milestones = FtReviewInsights.milestones(sessions)
        assertEquals(14, milestones.sessionCount)
        assertEquals(7 * 500.0 + 7 * 600.0, milestones.totalVolumeKgReps, 1e-6)
        assertEquals(140, milestones.totalReps)
    }

    // ── C 肌群状态与欠练排序 ──────────────────────────────────────

    @Test
    fun `肌群加权组数主次权重热身排除同组去重`() {
        val now = day(2026, 6, 10) + 12 * 3600_000L
        val recent = session(
            day(2026, 6, 9),
            sets = listOf(
                set("bench", 60.0, 10),
                set("bench", 60.0, 10),
                set("bench", 20.0, 10, warmup = true),
                set("row", 50.0, 10),
            ),
        )
        val old = session(day(2026, 4, 1), sets = listOf(set("bench", 60.0, 10))) // 28 天窗口外
        val states = FtReviewInsights.muscleStates(listOf(old, recent), now) { exerciseId ->
            when (exerciseId) {
                "bench" -> ExerciseMuscles(listOf("muscle_chest"), listOf("muscle_arms"))
                "row" -> ExerciseMuscles(listOf("muscle_back"), listOf("muscle_shoulders"))
                else -> null
            }
        }
        val byId = states.associateBy { it.id }
        assertEquals(2.0, byId.getValue("chest").weightedSets28, 1e-6) // primary 1 × 2 组
        assertEquals(1.0, byId.getValue("biceps").weightedSets28, 1e-6) // secondary 0.5 × 2 组
        // row: back→trapezius(1)，shoulders→trapezius(0.5)，同组取最高不叠加。
        assertEquals(1.0, byId.getValue("trapezius").weightedSets28, 1e-6)
        assertEquals(1, byId.getValue("chest").daysSince) // 昨天练过（旧记录不影响最近一次）
        assertEquals(4, byId.getValue("chest").level)
        assertNull(byId.getValue("tibialis").daysSince)
        assertEquals(0, byId.getValue("tibialis").level)

        // 粗肌群同源聚合：bench 胸 primary×2 + 手臂 secondary×2；row 背 primary + 肩 secondary。
        val status = FtReviewInsights.muscleStatus(listOf(old, recent), now) { exerciseId ->
            when (exerciseId) {
                "bench" -> ExerciseMuscles(listOf("muscle_chest"), listOf("muscle_arms"))
                "row" -> ExerciseMuscles(listOf("muscle_back"), listOf("muscle_shoulders"))
                else -> null
            }
        }
        assertEquals(FtReviewModel.COARSE_MUSCLE_IDS, status.groups.map { it.id })
        val groupById = status.groups.associateBy { it.id }
        assertEquals(2.0, groupById.getValue("muscle_chest").weightedSets28, 1e-6)
        assertEquals(1.0, groupById.getValue("muscle_arms").weightedSets28, 1e-6) // 0.5 × 2 组
        assertEquals(1.0, groupById.getValue("muscle_back").weightedSets28, 1e-6)
        assertEquals(0.5, groupById.getValue("muscle_shoulders").weightedSets28, 1e-6)
        assertEquals(1, groupById.getValue("muscle_chest").daysSince)
        assertNull(groupById.getValue("muscle_legs").daysSince) // 未练过
        assertEquals(0, groupById.getValue("muscle_legs").level)
        assertNull(groupById.getValue("muscle_core").daysSince)
    }

    @Test
    fun `天数着色等级边界`() {
        assertEquals(0, FtReviewInsights.recencyLevel(null))
        assertEquals(4, FtReviewInsights.recencyLevel(0))
        assertEquals(4, FtReviewInsights.recencyLevel(2))
        assertEquals(3, FtReviewInsights.recencyLevel(3))
        assertEquals(3, FtReviewInsights.recencyLevel(6))
        assertEquals(2, FtReviewInsights.recencyLevel(7))
        assertEquals(2, FtReviewInsights.recencyLevel(13))
        assertEquals(1, FtReviewInsights.recencyLevel(14))
        assertEquals(1, FtReviewInsights.recencyLevel(60))
    }

    @Test
    fun `部位排行未练过优先天数久优先同天数组数少优先`() {
        val states = listOf(
            MuscleState("chest", daysSince = 3, weightedSets28 = 6.0, level = 3),
            MuscleState("upper-back", daysSince = 9, weightedSets28 = 2.0, level = 2),
            MuscleState("tibialis", daysSince = null, weightedSets28 = 0.0, level = 0),
            MuscleState("calves", daysSince = 9, weightedSets28 = 0.5, level = 2),
            MuscleState("abs", daysSince = 0, weightedSets28 = 3.0, level = 4),
        )
        // 排行抽屉仍为 18 部位口径。
        val ranking = FtReviewInsights.muscleRanking(states).map { it.id }
        assertEquals(listOf("tibialis", "calves", "upper-back", "chest", "abs"), ranking)
    }

    @Test
    fun `粗肌群欠练Top3未练过优先天数久优先同值按固定序`() {
        val groups = listOf(
            MuscleGroupState("muscle_chest", daysSince = 3, weightedSets28 = 6.0, level = 3),
            MuscleGroupState("muscle_back", daysSince = 9, weightedSets28 = 2.0, level = 2),
            MuscleGroupState("muscle_shoulders", daysSince = 9, weightedSets28 = 0.5, level = 2),
            MuscleGroupState("muscle_arms", daysSince = 0, weightedSets28 = 3.0, level = 4),
            MuscleGroupState("muscle_legs", daysSince = null, weightedSets28 = 0.0, level = 0),
            MuscleGroupState("muscle_core", daysSince = null, weightedSets28 = 0.0, level = 0),
        )
        val top = FtReviewInsights.neglectedGroupTop(groups, 3).map { it.id }
        // 未练过最前（腿在核心前，固定序），其次同天数组数少的肩。
        assertEquals(listOf("muscle_legs", "muscle_core", "muscle_shoulders"), top)
    }

    // ── 数值文案 ──────────────────────────────────────────────────

    @Test
    fun `吨数与加权组数与带符号百分比文本`() {
        assertEquals("12.4", FtReviewInsights.tonsValueText(12400.0))
        assertEquals("2", FtReviewInsights.tonsValueText(2000.0))
        assertEquals("0.4", FtReviewInsights.tonsValueText(400.0))
        assertEquals("6.5", FtReviewInsights.weightedSetsText(6.5))
        assertEquals("6", FtReviewInsights.weightedSetsText(6.0))
        assertEquals("+12", FtReviewInsights.signedPercentText(12))
        assertEquals("-5", FtReviewInsights.signedPercentText(-5))
        assertEquals("0", FtReviewInsights.signedPercentText(0))
    }

    // ── fixture ───────────────────────────────────────────────────

    private fun day(year: Int, month1: Int, dayOfMonth: Int): Long {
        val cal = Calendar.getInstance()
        cal.clear()
        cal.set(year, month1 - 1, dayOfMonth)
        return cal.timeInMillis
    }

    private fun set(
        exerciseId: String,
        weight: Double,
        reps: Int,
        warmup: Boolean = false,
    ): WorkoutSet = WorkoutSet(
        setId = "set-$exerciseId-$weight-$reps-$warmup",
        exerciseId = exerciseId,
        weight = weight,
        reps = reps,
        rpe = 8.0,
        isWarmup = warmup,
    )

    private fun session(
        startedAt: Long,
        durationSeconds: Int = 1800,
        notes: String = "",
        sets: List<WorkoutSet> = listOf(set("ex", 50.0, 10)),
        planId: String = "user_plan_1",
        totalVolume: Double? = null,
    ): WorkoutSession = WorkoutSession(
        sessionId = "s-$startedAt-${notes.hashCode()}-$planId",
        planId = planId,
        dayId = "day_1",
        startedAt = startedAt,
        endedAt = startedAt + durationSeconds * 1000L,
        durationSeconds = durationSeconds,
        totalSets = sets.size,
        totalVolume = totalVolume ?: sets.filter { !it.isWarmup }.sumOf { it.weight * it.reps },
        fatigueScore = 0.0,
        sessionRpe = 8,
        notes = notes,
        sets = sets,
    )

    private fun plan(days: List<TrainingDay>, enabledAt: Long = day(2026, 6, 1)): UserPlan = UserPlan(
        id = "user_plan_1",
        name = "测试计划",
        coverColor = "#000000",
        targetAudience = "",
        weeklyFrequency = "",
        description = "",
        days = days,
        enabledAt = enabledAt,
    )
}
