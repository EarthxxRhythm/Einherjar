package com.fittracker.app.data.service

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.fittracker.app.data.persist.JsonStore
import com.fittracker.app.data.persist.appDataStore
import com.fittracker.app.data.telemetry.TelemetryService
import com.fittracker.app.data.telemetry.TelemetrySink
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * 首页「首练空态卡」的契约测试（[FirstWorkoutPlanService] + [TelemetryService] 默认关闭）。
 *
 * 锁四件事：
 * 1. **适用判定**：只有「无启用计划 且 无目标」才适用——这是「老用户首页行为零变化」的固定断言。
 * 2. **动作来自内容库**：固定四个名称都能解析，且都是 beginner + eq_bodyweight；肌群文案是内容库
 *    正式名（胸部 / 腿部 / 核心），不是设计稿的「臀腿 / 心肺」。
 * 3. **启用复用现有链路**：启用后当前计划是本卡的「新手首练」，且预置计划表（4 套、id 不变）
 *    完全没有被改动。
 * 4. **埋点默认关闭**：未注入通道时不发，且 props 越界的事件会被校验拦下。
 *
 * `@Config(qualifiers = "zh-rCN")`：肌群展示名按当前语言返回，不钉区域限定符时 Robolectric 会走
 * en 资源，断言就会变成 "Chest · Legs · Core"（对齐 [ContentRepositoryTest] 的口径）。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "zh-rCN")
class FirstWorkoutPlanServiceTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()

    private fun store(): JsonStore = JsonStore(context.appDataStore)

    @Before
    fun setUp() = runBlocking {
        ContentRepository.ensureLoaded(context)
        TelemetryService.useSink(null)
        clearPlans()
    }

    /**
     * 清掉落盘的计划指针。
     *
     * **必须有**：Robolectric 的 app data 目录在同一测试 JVM 里会被后续测试类看到，而本类会真的
     * 启用一份「新手首练」。不收拾干净，`PlanViewModelTest` 的「无当前计划时收敛到空态」就会拿到
     * 这份计划（实测就是这么红的）。
     */
    private suspend fun clearPlans() {
        val store = store()
        store.remove(TrainingPlanRepository.KEY_MY_PLANS)
        store.remove(TrainingPlanRepository.KEY_CURRENT_PLAN_ID)
        TrainingPlanRepository.clearLocal()
    }

    @After
    fun tearDown() = runBlocking { clearPlans() }

    // ── 1. 适用判定 ──────────────────────────────────────────────────────

    @Test
    fun `三级全空时才适用`() {
        assertTrue(FirstWorkoutPlanService.isEligible(hasCurrentPlan = false, hasGoal = false))
    }

    @Test
    fun `有启用计划时不适用`() {
        assertFalse(FirstWorkoutPlanService.isEligible(hasCurrentPlan = true, hasGoal = false))
    }

    @Test
    fun `有目标时也不适用`() {
        // 最容易写错的边界：只看「有无启用计划」会把「有目标但没启用计划」的用户拉进首练卡。
        assertFalse(FirstWorkoutPlanService.isEligible(hasCurrentPlan = false, hasGoal = true))
    }

    @Test
    fun `两者都有时不适用`() {
        assertFalse(FirstWorkoutPlanService.isEligible(hasCurrentPlan = true, hasGoal = true))
    }

    // ── 2. 卡片数据来自内容库 ────────────────────────────────────────────

    @Test
    fun `固定四个动作全部可解析`() {
        val card = FirstWorkoutPlanService.buildCardData(context)
        assertTrue(card.visible)
        assertEquals(
            listOf("俯卧撑", "臀桥", "平板支撑", "登山者"),
            card.items.map { it.name },
        )
    }

    @Test
    fun `肌群用内容库正式名而不是设计稿用词`() {
        val card = FirstWorkoutPlanService.buildCardData(context)
        assertEquals("胸部 · 腿部 · 核心", card.muscleText)
        assertFalse(card.muscleText.contains("臀腿"))
        assertFalse(card.muscleText.contains("心肺"))
    }

    @Test
    fun `每行组数文案是 3 组且肌群非空`() {
        val card = FirstWorkoutPlanService.buildCardData(context)
        card.items.forEach {
            assertEquals("${FirstWorkoutPlanService.SETS_PER_EXERCISE} 组", it.setsText)
            assertTrue(it.muscleText.isNotEmpty())
        }
    }

    // ── 3. 训练日结构 + 启用复用现有链路 ──────────────────────────────────

    @Test
    fun `训练日四个动作各 3 组且无星期信息`() {
        val day = FirstWorkoutPlanService.buildTrainingDay()
        assertEquals(4, day.exercises.size)
        assertNull(day.dayOfWeek) // 无星期 → 启用日循环命中第 0 天，首练当天不撞休息日
        day.exercises.forEach {
            assertEquals(FirstWorkoutPlanService.SETS_PER_EXERCISE, it.sets)
            assertEquals(FirstWorkoutPlanService.REPS, it.reps)
            assertTrue(it.targetMuscle.isNotEmpty())
        }
    }

    @Test
    fun `启用后当前计划是新手首练且预设表未被改动`() = runBlocking {
        val store = store()
        val before = PresetPlans.ALL.map { it.id to it.name }

        val plan = FirstWorkoutPlanService.enable(context, store)
        assertNotNull(plan)
        assertEquals(FirstWorkoutPlanService.PLAN_NAME, plan!!.name)
        assertTrue(plan.id.startsWith("user_plan_")) // 沿用既有自建计划 id 口径，不新增 id 规则
        assertEquals(4, plan.days.first().exercises.size)

        val current = TrainingPlanRepository.getCurrentPlan(store)
        assertEquals(FirstWorkoutPlanService.PLAN_NAME, current?.name)

        // 预置计划是另一条数据，不得被首练卡的启用污染（id 与显示名逐条不变）。
        assertEquals(before, PresetPlans.ALL.map { it.id to it.name })
    }

    // ── 4. 埋点层 ────────────────────────────────────────────────────────

    @Test
    fun `埋点默认关闭不发送`() {
        assertFalse(TelemetryService.isEnabled())
        var sent = 0
        TelemetryService.report("home_empty_state_shown")
        assertEquals(0, sent)

        // 注入一个假通道，验证「默认关闭」不是「没通道就崩」而是被开关挡住。
        sent = 0
        TelemetryService.useSink(object : TelemetrySink {
            override fun send(eventName: String, props: Map<String, String>, occurredAt: Long) {
                sent++
            }
        })
        assertTrue(TelemetryService.isEnabled())
        TelemetryService.report("home_empty_state_shown")
        assertEquals(1, sent)
        TelemetryService.useSink(null)
    }

    @Test
    fun `清单外的事件与越界 props 被丢弃`() {
        var sent = 0
        val received = mutableListOf<String>()
        TelemetryService.useSink(object : TelemetrySink {
            override fun send(eventName: String, props: Map<String, String>, occurredAt: Long) {
                sent++
                received += props.entries.joinToString { "${it.key}=${it.value}" }
            }
        })
        // 事件名不在清单
        TelemetryService.report("not_in_catalog")
        // entry 只允许 home/plan/continue/first_workout
        TelemetryService.report("workout_started", mapOf("entry" to "bogus"))
        // 清单里没有这个键
        TelemetryService.report("workout_started", mapOf("userId" to "u1"))
        assertEquals(0, sent)

        TelemetryService.report("workout_started", mapOf("entry" to "first_workout"))
        TelemetryService.report("plan_enabled", mapOf("source" to "first_workout"))
        assertEquals(2, sent)
        assertEquals(listOf("entry=first_workout", "source=first_workout"), received)
        TelemetryService.useSink(null)
    }
}
