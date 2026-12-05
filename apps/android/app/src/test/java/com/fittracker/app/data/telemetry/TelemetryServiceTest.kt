package com.fittracker.app.data.telemetry

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * TelemetryService 自校验单测（Android 侧，与鸿蒙 `TelemetryService.test.ets` 同口径）。
 *
 * 锁四件事：
 * 1. **四类本地丢弃各记一条计数**：未知事件 / 未知 prop 键 / 枚举值越界 / 其他 props 问题。
 *    分类不能靠「都记成 dropped」——分不开就查不出是哪一种写错了。
 * 2. **计数可读**：`dropSummary()` 只列非零项，全零时是「无丢弃」而不是空串。
 * 3. **4xx 不重试且单独计数**：`noteHttpStatus(4xx)` 记 [TelemetryDropReason.HTTP_4XX] 且
 *    [TelemetryService.isRetryableStatus] 为 false；5xx / 网络错误记 HTTP_ERROR 可重发；
 *    2xx 不计丢弃。
 * 4. **绝不上抛**：越界调用不抛异常、不进 sink（埋点是旁路，不能影响登录与训练）。
 *
 * `@Config(sdk = [34])`：本类不碰资源，但要 Robolectric 提供 `android.util.Log`。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class TelemetryServiceTest {

    private class RecordingSink : TelemetrySink {
        val names = mutableListOf<String>()

        override fun send(eventName: String, props: Map<String, String>, occurredAt: Long) {
            names += eventName
        }
    }

    @Before
    fun setUp() {
        TelemetryService.useSink(null)
        TelemetryService.resetDropCounts()
    }

    @Test
    fun `四类本地丢弃各记一条`() {
        val sink = RecordingSink()
        TelemetryService.useSink(sink)

        TelemetryService.report("not_in_catalog")                                   // 未知事件
        TelemetryService.report("workout_started", mapOf("where" to "home"))        // 未知 prop 键
        TelemetryService.report("workout_started", mapOf("entry" to "nowhere"))     // 枚举值越界
        TelemetryService.report("home_empty_state_shown", mapOf("source" to "x"))   // 其他 props 问题

        val counts = TelemetryService.dropCounts()
        assertEquals(1, counts[TelemetryDropReason.UNKNOWN_EVENT])
        assertEquals(1, counts[TelemetryDropReason.UNKNOWN_PROP_KEY])
        assertEquals(1, counts[TelemetryDropReason.ENUM_VALUE_OUT_OF_RANGE])
        assertEquals(1, counts[TelemetryDropReason.OTHER_PROPS])
        // 一条都没送出去。
        assertEquals(0, sink.names.size)
    }

    @Test
    fun `合规事件不被误杀且计数不动`() {
        val sink = RecordingSink()
        TelemetryService.useSink(sink)

        TelemetryService.report("workout_started", mapOf("entry" to "home"))
        TelemetryService.report("home_empty_state_shown")

        assertEquals(2, sink.names.size)
        assertEquals("无丢弃", TelemetryService.dropSummary())
        assertTrue(TelemetryService.dropCounts().isEmpty())
    }

    @Test
    fun `summary 只列非零项且可读`() {
        TelemetryService.useSink(RecordingSink())

        TelemetryService.report("nope")
        TelemetryService.report("workout_started", mapOf("entry" to "nope"))
        TelemetryService.report("workout_started", mapOf("entry" to "nope"))

        assertEquals(1, TelemetryService.dropCount(TelemetryDropReason.UNKNOWN_EVENT))
        assertEquals(2, TelemetryService.dropCount(TelemetryDropReason.ENUM_VALUE_OUT_OF_RANGE))
        assertEquals(
            "unknown_event=1 enum_value_out_of_range=2",
            TelemetryService.dropSummary(),
        )
    }

    @Test
    fun `4xx 记 http_4xx 且不重试`() {
        TelemetryService.noteHttpStatus(400)
        TelemetryService.noteHttpStatus(404)
        TelemetryService.noteHttpStatus(422)

        assertEquals(3, TelemetryService.dropCount(TelemetryDropReason.HTTP_4XX))
        assertEquals(0, TelemetryService.dropCount(TelemetryDropReason.HTTP_ERROR))
        assertFalse(TelemetryService.isRetryableStatus(400))
        assertFalse(TelemetryService.isRetryableStatus(404))
        assertFalse(TelemetryService.isRetryableStatus(499))
    }

    @Test
    fun `5xx 与网络错误记 http_error 且可重发`() {
        TelemetryService.noteHttpStatus(500)
        TelemetryService.noteHttpStatus(0)

        assertEquals(2, TelemetryService.dropCount(TelemetryDropReason.HTTP_ERROR))
        assertEquals(0, TelemetryService.dropCount(TelemetryDropReason.HTTP_4XX))
        assertTrue(TelemetryService.isRetryableStatus(500))
        assertTrue(TelemetryService.isRetryableStatus(0))
    }

    @Test
    fun `2xx 不计丢弃`() {
        TelemetryService.noteHttpStatus(204)
        assertEquals("无丢弃", TelemetryService.dropSummary())
    }

    @Test
    fun `越界上报不抛异常`() {
        // 关闭态调用是空操作：不计数、不抛。
        assertFalse(TelemetryService.isEnabled())
        TelemetryService.report("unknown_event_name")
        assertEquals("无丢弃", TelemetryService.dropSummary())

        TelemetryService.useSink(RecordingSink())
        TelemetryService.report("unknown_event_name", mapOf("a" to "b"))
        assertEquals(1, TelemetryService.dropCount(TelemetryDropReason.UNKNOWN_EVENT))
    }

    @Test
    fun `每个 reason 都有计数`() {
        TelemetryDropReason.values().forEach { reason ->
            TelemetryService.recordDrop(reason)
            assertEquals(1, TelemetryService.dropCount(reason))
        }
        assertEquals(TelemetryDropReason.values().size, TelemetryService.dropSummary().split(" ").size)
    }
}
