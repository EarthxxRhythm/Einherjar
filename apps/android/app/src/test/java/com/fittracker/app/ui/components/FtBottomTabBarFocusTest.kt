package com.fittracker.app.ui.components

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.unit.dp
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.requestFocus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * 底栏的**焦点可达性与遍历顺序**契约（键盘 / D-pad / 蓝牙遥控）。
 *
 * ── 为什么必须用可跑的测试，而不是敲 TAB 截图 ─────────────────────
 * 2026-12-05 真机连按 26 次 `KEYCODE_TAB` 只在四个 Tab 槽之间循环，一次也没截到训练键的焦点环。
 * 三种可能（键不在遍历序里 / 被页面元素抢完一轮 / 深色环与键底融在一起）**用截图分辨不了**，
 * 而 Compose 的焦点是框架内部状态，设备侧 `uiautomator dump` 里 90 个节点全 `focused=false`，
 * 那条路同样不可靠。唯一能定死的是在组合内部读 `SemanticsProperties.Focused`。
 *
 * ── 本文件断言什么 ─────────────────────────────────────────
 * 1. **可达**：四枚槽位与训练键都能被 `requestFocus()` 拿到焦点（`assertIsFocused()` 通过）；
 * 2. **顺序**：从第一枚开始 `FocusManager.moveFocus(Next)` 连续前进，依次是
 *    `首页 → 计划 → 回顾 → 我的 → 开始训练`（训练键在遍历序里、且在最后一格之后）；
 * 3. **不串色**：焦点移动不改变 `currentRouteId`（选中只看滑块位置 / 提交值）。
 *
 * 走 Robolectric 在 JVM 上跑，不依赖设备（`testImplementation(ui-test-junit4)` 已在依赖里，
 * 见 `FtCanvasLayoutTest` 同一套基建）。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class FtBottomTabBarFocusTest {

    @get:Rule
    val compose: ComposeContentTestRule = createComposeRule()

    /** 语义朗读前缀：槽位是「首页，已选中」这种动态文案，故用 substring 匹配。 */
    private val labels = listOf("首页", "计划", "回顾", "我的", "开始训练")

    private lateinit var focusManager: FocusManager
    private var selected by mutableStateOf("home")
    private var workoutClicks = 0

    private fun setBar() {
        compose.setContent {
            // 固定 411dp 宽度：与实测机（476dpi 下 422dp）同一档，走「组居中」分支。
            Box(Modifier.width(411.dp)) {
                focusManager = LocalFocusManager.current
                FtBottomTabBar(
                    currentRouteId = selected,
                    onSelect = { selected = it },
                    onWorkout = { workoutClicks++ },
                )
            }
        }
    }

    /** 读出当前获得焦点的那个元素的语义前缀（没有则为 "none"）。 */
    private fun focusedLabel(): String =
        labels.firstOrNull { label ->
            compose.onAllNodes(hasContentDescription(label, substring = true))
                .fetchSemanticsNodes()
                .any { node ->
                    node.config.contains(SemanticsProperties.Focused) &&
                        node.config[SemanticsProperties.Focused]
                }
        } ?: "none"

    // ── 1. 可达性 ────────────────────────────────────────────────

    @Test
    fun `训练键可获焦`() {
        setBar()
        compose.onNode(hasContentDescription("开始训练")).requestFocus()
        compose.onNode(hasContentDescription("开始训练")).assertIsFocused()
        assertEquals("开始训练", focusedLabel())
    }

    @Test
    fun `四个槽位都能单独获焦`() {
        setBar()
        for (label in labels.take(4)) {
            compose.onNode(hasContentDescription(label, substring = true)).requestFocus()
            compose.onNode(hasContentDescription(label, substring = true)).assertIsFocused()
            assertEquals(label, focusedLabel())
        }
    }

    // ── 2. 遍历顺序：slot×4 → 训练键 ─────────────────────────────

    @Test
    fun `TAB 遍历顺序是四个槽位再训练键`() {
        setBar()
        compose.onNode(hasContentDescription("首页", substring = true)).requestFocus()
        assertEquals("起点应为首页", "首页", focusedLabel())

        val visited = mutableListOf("首页")
        repeat(4) {
            compose.runOnIdle { focusManager.moveFocus(FocusDirection.Next) }
            val next = focusedLabel()
            assertTrue("第 ${visited.size} 次 Next 后焦点丢失（none）", next != "none")
            visited += next
        }

        assertEquals(
            "焦点顺序必须是 四槽 → 训练键",
            listOf("首页", "计划", "回顾", "我的", "开始训练"),
            visited,
        )
    }

    @Test
    fun `Shift-TAB 反向遍历回到槽位而不是丢焦`() {
        setBar()
        compose.onNode(hasContentDescription("开始训练")).requestFocus()
        compose.runOnIdle { focusManager.moveFocus(FocusDirection.Previous) }
        assertEquals("我的", focusedLabel())
    }

    // ── 3. 焦点不参与选中判断 ────────────────────────────────────

    @Test
    fun `焦点移动不改变选中项`() {
        setBar()
        compose.onNode(hasContentDescription("首页", substring = true)).requestFocus()
        compose.runOnIdle { focusManager.moveFocus(FocusDirection.Next) }
        assertEquals("计划", focusedLabel())
        // 选中仍是 home：焦点只是可见性状态，提交只在点击/拖动松手时发生。
        // 「首页」仍带着「，已选中」后缀即证明 currentRouteId 没被焦点移动改写。
        compose.onNode(hasContentDescription("首页，已选中", substring = true)).assertExists()
        assertEquals(0, workoutClicks)
    }
}
