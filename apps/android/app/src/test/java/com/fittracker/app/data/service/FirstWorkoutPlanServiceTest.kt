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
 * 锁六件事：
 * 1. **适用判定**：只有「无启用计划 且 无目标」才适用——这是「老用户首页行为零变化」的固定断言。
 * 2. **按 id 解析、名称与肌群来自内容库对象**：卡上的名字逐条等于 `getExercise(id).nameZh`，
 *    而不是测试或实现里的中文字面量；四个 id 都必须能解析（beginner + eq_bodyweight）。
 * 3. **不足 3 个就不显示**：门槛是纯函数，0/1/2 → 不显示，3/4 → 显示。
 * 4. **启用复用现有链路**：启用后当前计划是本卡的「新手首练」，且预置计划表（4 套、id 不变）
 *    完全没有被改动。
 * 5. **D5 启用时点 = 首次落草稿且有进度**（口径变更：旧口径是「进训练页即启用」）：
 *    零进度草稿 / 没有草稿 / 非首练来源的草稿 → 一律不产生计划；有进度 → 启用且沿用草稿的
 *    plan id（首页周进度按 planId + dayId 去重，id 必须一路一致）。
 * 6. **埋点默认关闭**：未注入通道时不发，且 props 越界的事件会被校验拦下。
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
        // 闸口也要复位：否则上一个用例打开的同意会漏到本类的其它断言里。
        TelemetryService.setAnonymousEnabled(false)
        clearPlans()
    }

    /**
     * 清掉落盘的计划与当前指针。
     *
     * **键名必须用仓储的 `STORE_KEY` / `CURRENT_PLAN_KEY`**（`fit_tracker_plans` /
     * `fit_tracker_current_plan_id`），不是 `KEY_MY_PLANS` / `KEY_CURRENT_PLAN_ID`——
     * 那两个是鸿蒙源键名，安卓把它俩折叠成了这两个 `fit_tracker_*` 键。用错键名清不掉，
     * `PlanViewModelTest`「无当前计划时收敛到空态」会拿到本类启用的「新手首练」（实测就这么红）。
     */
    /** 一份「从首练卡进来」的草稿：planId 用刚生成的那个，内容与训练页一致。 */
    private fun firstWorkoutDraft(completedSets: Int): WorkoutDraftSnapshot {
        val draft = createEmptyWorkoutDraftSnapshot(System.currentTimeMillis())
        return draft.copy(
            planId = FirstWorkoutPlanService.generatePlanId(),
            planName = FirstWorkoutPlanService.PLAN_NAME,
            dayLabel = FirstWorkoutPlanService.DAY_LABEL,
            totalTargetSets = FirstWorkoutPlanService.EXERCISE_IDS.size *
                FirstWorkoutPlanService.SETS_PER_EXERCISE,
            completedSets = completedSets,
        )
    }

    private suspend fun clearPlans() {
        val store = store()
        store.remove(TrainingPlanRepository.STORE_KEY)
        store.remove(TrainingPlanRepository.CURRENT_PLAN_KEY)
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
    fun `四个固定 id 全部可解析且为入门自重`() {
        assertEquals(4, FirstWorkoutPlanService.EXERCISE_IDS.size)
        FirstWorkoutPlanService.EXERCISE_IDS.forEach { id ->
            val content = ContentRepository.getExercise(id)
            assertNotNull("内容库里没有 $id", content)
            assertEquals("beginner", content!!.difficulty)
            assertTrue(content.equipmentIds.contains("eq_bodyweight"))
        }
    }

    @Test
    fun `卡上的动作名与顺序逐条等于内容库对象`() {
        val card = FirstWorkoutPlanService.buildCardData(context)
        assertTrue(card.visible)
        assertEquals(FirstWorkoutPlanService.EXERCISE_IDS.size, card.items.size)
        FirstWorkoutPlanService.EXERCISE_IDS.forEachIndexed { index, id ->
            val content = ContentRepository.getExercise(id)
            assertNotNull(content)
            // 名字必须是内容库字段值——实现与测试里都没有写死的中文动作名。
            assertEquals(content!!.nameZh, card.items[index].name)
        }
    }

    @Test
    fun `解析不足 3 个动作时不显示卡片`() {
        assertFalse(FirstWorkoutPlanService.isCardVisible(0))
        assertFalse(FirstWorkoutPlanService.isCardVisible(1))
        assertFalse(FirstWorkoutPlanService.isCardVisible(2))
        assertEquals(3, FirstWorkoutPlanService.MIN_ACTIONS)
    }

    @Test
    fun `3 个及以上才显示卡片`() {
        assertTrue(FirstWorkoutPlanService.isCardVisible(3))
        assertTrue(FirstWorkoutPlanService.isCardVisible(FirstWorkoutPlanService.EXERCISE_IDS.size))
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

    @Test
    fun `进训练页后一组不录就退出 不产生任何计划`() = runBlocking {
        val store = store()
        GoalRepository.clearSavedGoal(store)
        clearPlans()

        val enabled = FirstWorkoutPlanService.enableOnDraftPersist(store, firstWorkoutDraft(completedSets = 0))

        assertNull(enabled)
        assertNull(TrainingPlanRepository.getCurrentPlan(store))
    }

    @Test
    fun `没有草稿时也不产生计划`() = runBlocking {
        val store = store()
        GoalRepository.clearSavedGoal(store)
        clearPlans()

        assertNull(FirstWorkoutPlanService.enableOnDraftPersist(store, null))
        assertNull(TrainingPlanRepository.getCurrentPlan(store))
    }

    @Test
    fun `有进度草稿才启用 且沿用草稿的 plan id`() = runBlocking {
        val store = store()
        GoalRepository.clearSavedGoal(store)
        clearPlans()
        val draft = firstWorkoutDraft(completedSets = FirstWorkoutPlanService.SETS_PER_EXERCISE)

        val enabled = FirstWorkoutPlanService.enableOnDraftPersist(store, draft)

        assertNotNull(enabled)
        assertEquals(draft.planId, enabled!!.id)
        assertEquals(draft.planId, TrainingPlanRepository.getCurrentPlan(store)?.id)
    }

    @Test
    fun `整场完成不落草稿也启用 —— 第二个启用时点`() = runBlocking {
        val store = store()
        GoalRepository.clearSavedGoal(store)
        clearPlans()
        val planId = FirstWorkoutPlanService.generatePlanId()

        val enabled = FirstWorkoutPlanService.enableOnWorkoutFinish(store, FirstWorkoutPlanService.PLAN_NAME, planId)

        assertNotNull(enabled)
        assertEquals(planId, enabled!!.id)
        assertEquals(planId, TrainingPlanRepository.getCurrentPlan(store)?.id)
    }

    @Test
    fun `只进入训练页未完成未落草稿 不启用`() = runBlocking {
        val store = store()
        GoalRepository.clearSavedGoal(store)
        clearPlans()
        val trigger = FirstWorkoutPlanService.Trigger(
            planName = FirstWorkoutPlanService.PLAN_NAME,
            planId = FirstWorkoutPlanService.generatePlanId(),
            hasProgressDraft = false,
            finished = false,
        )

        assertNull(FirstWorkoutPlanService.enableOnTrigger(store, trigger))
        assertNull(TrainingPlanRepository.getCurrentPlan(store))
    }

    @Test
    fun `非首练来源的整场完成 不启用`() = runBlocking {
        val store = store()
        GoalRepository.clearSavedGoal(store)
        clearPlans()

        assertNull(
            FirstWorkoutPlanService.enableOnWorkoutFinish(
                store, "别的计划", FirstWorkoutPlanService.generatePlanId(),
            ),
        )
        assertNull(TrainingPlanRepository.getCurrentPlan(store))
    }

    @Test
    fun `已有当前计划时整场完成不重复启用`() = runBlocking {
        val store = store()
        GoalRepository.clearSavedGoal(store)
        clearPlans()
        val first = FirstWorkoutPlanService.enableOnDraftPersist(
            store, firstWorkoutDraft(completedSets = FirstWorkoutPlanService.SETS_PER_EXERCISE),
        )
        assertNotNull(first)

        assertNull(
            FirstWorkoutPlanService.enableOnWorkoutFinish(
                store, FirstWorkoutPlanService.PLAN_NAME, FirstWorkoutPlanService.generatePlanId(),
            ),
        )
        assertEquals(first!!.id, TrainingPlanRepository.getCurrentPlan(store)?.id)
    }

    @Test
    fun `非首练来源的草稿不启用首练计划`() = runBlocking {
        val store = store()
        GoalRepository.clearSavedGoal(store)
        clearPlans()
        val draft = firstWorkoutDraft(completedSets = 3).copy(planName = "别的计划")

        assertNull(FirstWorkoutPlanService.enableOnDraftPersist(store, draft))
        assertNull(TrainingPlanRepository.getCurrentPlan(store))
    }

    // ── 4. 埋点层 ────────────────────────────────────────────────────────

    @Test
    fun `埋点默认关闭时不进入通道（假通道验证链路，不证明投递）`() {
        // 边界写死：本轮不实现 HttpTelemetrySink，sink 恒未接线，所以下面这段只能证明
        // 「关闭态下 report 早返回」。任何依赖「真的发出去了」的断言必须先过
        // TelemetryService.requireWiredSink()，否则就是真空通过。
        assertEquals(TelemetryService.DELIVERY_NOT_WIRED, TelemetryService.deliveryState())
        assertFalse(TelemetryService.isEnabled())
        var sent = 0
        TelemetryService.report("home_empty_state_shown")
        assertEquals(0, sent)

        // 注入一个假通道 + 给出用户同意，验证「没通道就崩」不是这条链路的失败模式。
        // 注意两个条件是分开的：useSink = 有通道；setAnonymousEnabled(true) = 用户同意。
        sent = 0
        TelemetryService.setAnonymousEnabled(true)
        TelemetryService.useSink(object : TelemetrySink {
            override fun send(
                eventName: String,
                props: Map<String, String>,
                numbers: Map<String, Int>,
                occurredAt: Long,
            ) {
                sent++
            }
        })
        assertTrue(TelemetryService.isEnabled())
        TelemetryService.report("home_empty_state_shown")
        assertEquals(1, sent)
        TelemetryService.useSink(null)
        TelemetryService.setAnonymousEnabled(false)
    }

    @Test
    fun `清单外的事件与越界 props 被丢弃`() {
        var sent = 0
        val received = mutableListOf<String>()
        // 先给出同意，否则所有事件都会被闸口挡住、测试会以「全 0」真空通过。
        TelemetryService.setAnonymousEnabled(true)
        TelemetryService.useSink(object : TelemetrySink {
            override fun send(
                eventName: String,
                props: Map<String, String>,
                numbers: Map<String, Int>,
                occurredAt: Long,
            ) {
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
