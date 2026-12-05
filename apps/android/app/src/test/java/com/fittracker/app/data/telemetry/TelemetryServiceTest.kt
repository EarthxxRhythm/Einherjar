package com.fittracker.app.data.telemetry

import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.test.core.app.ApplicationProvider
import com.fittracker.app.data.persist.JsonStore
import com.fittracker.app.data.persist.appDataStore
import com.fittracker.app.data.service.SettingsService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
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

        override fun send(
                eventName: String,
                props: Map<String, String>,
                numbers: Map<String, Int>,
                occurredAt: Long,
            ) {
            names += eventName
        }
    }

    private companion object {
        const val OCCURRED_AT = 1764928353123L
    }

    @get:Rule
    val tempFolder: org.junit.rules.TemporaryFolder = org.junit.rules.TemporaryFolder()

    @Before
    fun setUp() {
        TelemetryService.useSink(null)
        TelemetryService.setAnonymousEnabled(false)
        TelemetryService.resetDropCounts()
    }

    /**
     * 接线并**同时**给出用户同意。
     *
     * 两个条件是分开的：`useSink` 只代表「有通道」，`setAnonymousEnabled(true)` 才代表
     * 「用户同意送」。忘了后者时事件不会离开进程，断言会以「0 发送」的形式静默失败，
     * 所以凡是要断言「真的发出去了」的用例都走这里。
     */
    private fun wireSink(sink: TelemetrySink) {
        TelemetryService.useSink(sink)
        TelemetryService.setAnonymousEnabled(true)
    }

    @Test
    fun `四类本地丢弃各记一条`() {
        val sink = RecordingSink()
        wireSink(sink)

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
        wireSink(sink)

        TelemetryService.report("workout_started", mapOf("entry" to "home"))
        TelemetryService.report("home_empty_state_shown")

        assertEquals(2, sink.names.size)
        assertEquals("无丢弃", TelemetryService.dropSummary())
        assertTrue(TelemetryService.dropCounts().isEmpty())
    }

    @Test
    fun `summary 只列非零项且可读`() {
        wireSink(RecordingSink())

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

    /**
     * 未接线守卫。
     *
     * 本轮**不实现 HttpTelemetrySink**（依赖迁移上线 + token + 重试队列，单独成任务），所以
     * [TelemetryService] 的 sink 恒为 null。此时 [TelemetryService.report] 在第一行早返回，
     * 「零上报」**永远为真**——它不能证明「真的没发」，只能证明本地早返回。依赖投递的断言必须先过
     * [TelemetryService.requireWiredSink]。
     */
    @Test
    fun `未接线时 requireWiredSink 抛错而不是静默通过`() {
        TelemetryService.useSink(null)
        assertEquals(TelemetryService.DELIVERY_NOT_WIRED, TelemetryService.deliveryState())

        var threw = false
        try {
            TelemetryService.requireWiredSink()
        } catch (expected: IllegalStateException) {
            threw = true
        }
        assertTrue(threw)
    }

    @Test
    fun `注入假通道后守卫通过且事件真的到达通道`() {
        val sink = RecordingSink()
        wireSink(sink)
        assertEquals(TelemetryService.DELIVERY_WIRED, TelemetryService.deliveryState())
        TelemetryService.requireWiredSink()

        TelemetryService.report("workout_started", mapOf("entry" to "home"))
        assertEquals(1, sink.names.size)

        // 反证：假通道只证明「服务层把事件交给了 sink」，不证明任何网络投递。
        TelemetryService.useSink(null)
        TelemetryService.report("workout_started", mapOf("entry" to "home"))
        assertEquals(1, sink.names.size)
    }

    @Test
    fun `数值型 prop 发真数字不带引号`() {
        val body = TelemetryService.buildTelemetryPayload(
            "workout_completed",
            emptyMap(),
            1764928353123L,
            "install_abc123",
            "android",
            "1.0.0",
            numbers = mapOf("exercise_count" to 4),
        )
        val parsed = JSONObject(body)
        assertTrue(parsed.has("props"))
        // 必须是 number（服务端按 jsonb_typeof = number 校验），不是字符串 "4"
        assertTrue(parsed.getJSONObject("props").get("exercise_count") is Number)
        assertEquals(4, parsed.getJSONObject("props").getInt("exercise_count"))
        assertFalse(body.contains("\"exercise_count\":\"4\""))
        // 逐字锁死整条报文（字段顺序、数值不带引号、无多余键）。鸿蒙侧同一用例断言的是
        // 只差 `platform` 一个值的那一条——两端形状不一致时这里会红。
        assertEquals(
            "{\"event_name\":\"workout_completed\",\"occurred_at\":\"2025-12-05T09:52:33.123Z\"," +
                "\"install_id\":\"install_abc123\",\"platform\":\"android\",\"app_version\":\"1.0.0\"," +
                "\"props\":{\"exercise_count\":4}}",
            body,
        )
    }

    @Test
    fun `数值键发成字符串算其他 props 问题且不进 sink`() {
        val sink = RecordingSink()
        wireSink(sink)
        // 这是本轮修的坑：老 API 只能传字符串，服务端会按 jsonb_typeof <> 'number' 硬拒。
        TelemetryService.report("workout_completed", mapOf("exercise_count" to "4"))
        assertEquals(1, TelemetryService.dropCount(TelemetryDropReason.OTHER_PROPS))
        assertEquals(0, sink.names.size)
    }

    @Test
    fun `枚举键发成数字算其他 props 问题`() {
        val sink = RecordingSink()
        wireSink(sink)
        TelemetryService.report("plan_enabled", numbers = mapOf("source" to 3))
        assertEquals(1, TelemetryService.dropCount(TelemetryDropReason.OTHER_PROPS))
        assertEquals(0, sink.names.size)
    }

    @Test
    fun `负数算其他 props 问题`() {
        wireSink(RecordingSink())
        TelemetryService.report("workout_completed", numbers = mapOf("exercise_count" to -1))
        assertEquals(1, TelemetryService.dropCount(TelemetryDropReason.OTHER_PROPS))
    }

    @Test
    fun `同一个键同时出现在两条通道算其他 props 问题`() {
        wireSink(RecordingSink())
        TelemetryService.report(
            "workout_completed",
            props = mapOf("exercise_count" to "4"),
            numbers = mapOf("exercise_count" to 4),
        )
        assertEquals(1, TelemetryService.dropCount(TelemetryDropReason.OTHER_PROPS))
    }

    @Test
    fun `合法数值事件正常进 sink`() {
        val sink = RecordingSink()
        wireSink(sink)
        TelemetryService.report("workout_completed", numbers = mapOf("exercise_count" to 4))
        assertEquals(listOf("workout_completed"), sink.names)
    }

    /**
     * 服务端 `20261205000000_telemetry_events.sql` 的 props_not_object 分支：
     * `if new.props is not null and jsonb_typeof(new.props) <> 'object'` → 整行硬拒。
     * `[]` 的类型是 array，所以**无 props 的事件必须整条省略 props 字段**；而本地
     * `isAllowed()` 对空 props 是放行的，所以这条只能靠报文断言锁住。
     */
    @Test
    fun `无 props 的事件整条省略 props 不得发空数组`() {
        val body = TelemetryService.buildTelemetryPayload(
            "home_empty_state_shown",
            emptyMap(),
            OCCURRED_AT,
            "install_abc123",
            "android",
            "1.0.0",
        )
        val parsed = JSONObject(body)
        // 键**不存在**（has=false），不是「空对象 / 空数组」：服务端按 jsonb_typeof 判，
        // `[]` 是 array、`{}` 会走键校验，只有「没有这个字段」是安全形状。
        assertFalse(parsed.has("props"))
        assertEquals("home_empty_state_shown", parsed.getString("event_name"))
        assertEquals("install_abc123", parsed.getString("install_id"))
        assertEquals("android", parsed.getString("platform"))
        assertEquals("1.0.0", parsed.getString("app_version"))
    }

    @Test
    fun `另外两个无 props 的事件同样不出现 props 键`() {
        listOf("review_viewed", "home_empty_state_shown").forEach { event ->
            val parsed = JSONObject(
                TelemetryService.buildTelemetryPayload(event, emptyMap(), OCCURRED_AT, "install_abc123", "android", "1.0.0"),
            )
            assertFalse("$event 报文不得含 props 键", parsed.has("props"))
        }
    }

    @Test
    fun `有 props 的事件 props 是对象而不是数组`() {
        val body = TelemetryService.buildTelemetryPayload(
            "plan_enabled",
            mapOf("source" to "preset"),
            OCCURRED_AT,
            "install_abc123",
            "android",
            "1.0.0",
        )
        val parsed = JSONObject(body)
        assertTrue(parsed.has("props"))
        assertEquals("preset", parsed.getJSONObject("props").getString("source"))
        // 转义正确性：值里带引号时不得破出字符串
        val escaped = TelemetryService.buildTelemetryPayload(
            "review_viewed",
            emptyMap(),
            OCCURRED_AT,
            "install_\"x\"",
            "android",
            "1.0.0",
        )
        assertTrue(escaped.contains("\"install_id\":\"install_\\\"x\\\"\""))
    }

    @Test
    fun `occurred_at 是 ISO UTC 且到毫秒`() {
        val body = TelemetryService.buildTelemetryPayload(
            "review_viewed",
            emptyMap(),
            OCCURRED_AT,
            "install_abc123",
            "android",
            "1.0.0",
        )
        // 1764928353123 → 2025-12-05T09:52:33.123Z（UTC，与鸿蒙 Date.toISOString() 同形）
        assertTrue(body.contains("\"occurred_at\":\"2025-12-05T09:52:33.123Z\""))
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
        // 无通道：直接早返回，不计数、不抛。
        assertFalse(TelemetryService.isEnabled())
        TelemetryService.report("unknown_event_name")
        assertEquals("无丢弃", TelemetryService.dropSummary())

        // 有通道 + 同意：越界事件只记计数，不抛。
        wireSink(RecordingSink())
        TelemetryService.report("unknown_event_name", mapOf("a" to "b"))
        assertEquals(1, TelemetryService.dropCount(TelemetryDropReason.UNKNOWN_EVENT))
    }

    /**
     * 闸口：三种「零上报」必须分开断言。
     *
     * 1) 没通道 → 0 发送，且**不增任何 reason**；
     * 2) 有通道但闸口关 → 0 发送，且**不增任何 reason**（没请求，就不是坏载荷）；
     * 3) 通道 + 同意 → 1 发送；
     * 4) 通道 + 同意 + 白名单外 → 0 发送，但 `unknown_event` +1（与前三种零可分辨）。
     *
     * 参考口径同 `FirstWorkoutPlanServiceTest`「注入假 sink 数 sent」那三条。
     */
    @Test
    fun `三种零与一次真发送可分：没通道、闸口关、白名单外、通道加同意`() {
        var sent = 0
        val sink = object : TelemetrySink {
            override fun send(
                eventName: String,
                props: Map<String, String>,
                numbers: Map<String, Int>,
                occurredAt: Long,
            ) {
                sent++
            }
        }

        // 1) 没通道 → 0 发送、不增任何 reason
        TelemetryService.useSink(null)
        TelemetryService.setAnonymousEnabled(true)
        TelemetryService.report("review_viewed")
        assertEquals(0, sent)
        assertTrue(TelemetryService.dropCounts().isEmpty())

        // 2) 有通道但闸口关 → 0 发送、也不增任何 reason
        TelemetryService.useSink(sink)
        TelemetryService.setAnonymousEnabled(false)
        assertEquals(TelemetryService.DELIVERY_WIRED, TelemetryService.deliveryState())
        assertTrue(TelemetryService.isWired())
        assertFalse(TelemetryService.isEnabled())
        TelemetryService.report("review_viewed")
        assertEquals(0, sent)
        assertTrue(TelemetryService.dropCounts().isEmpty())

        // 3) 通道 + 同意 → 真的交给 sink
        TelemetryService.setAnonymousEnabled(true)
        assertTrue(TelemetryService.isEnabled())
        TelemetryService.report("review_viewed")
        assertEquals(1, sent)
        assertTrue(TelemetryService.dropCounts().isEmpty())

        // 4) 通道 + 同意 + 白名单外 → 不发送，但计一类 reason
        TelemetryService.report("not_in_catalog")
        assertEquals(1, sent)
        assertEquals(1, TelemetryService.dropCount(TelemetryDropReason.UNKNOWN_EVENT))
    }

    /**
     * 闸口必须**真的消费设置**（这正是此前缺的那一环：设置只有存储与回显，没有消费点）。
     *
     * 读设置与写开关两个入口都要镜像，否则「界面关掉了、进程里还是 true」。
     */
    @Test
    fun `闸口读设置：读盘与写开关都会镜像到上报层`() = runBlocking {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        val store = JsonStore(context.appDataStore)

        TelemetryService.setAnonymousEnabled(false)
        SettingsService.setAnonymousData(store, true)
        assertTrue(TelemetryService.isAnonymousEnabled())
        // 读盘同样镜像（启动路径就是这一支）
        assertEquals(true, SettingsService.loadSettings(store).anonymousData)
        assertTrue(TelemetryService.isAnonymousEnabled())

        SettingsService.setAnonymousData(store, false)
        assertFalse(TelemetryService.isAnonymousEnabled())
        SettingsService.loadSettings(store)
        assertFalse(TelemetryService.isAnonymousEnabled())
    }

    /**
     * fail-closed 失败注入：**读设置真的失败**时，闸口必须关上。
     *
     * 先前只验过「值为 false」；没验「读不出来」。两者对实现的要求不同：前者靠逻辑分支，
     * 后者靠异常路径也必须按「未同意」处理——否则坏盘时会退回默认值之外的任何状态。
     *
     * 注入手段：把 DataStore 的落盘路径放一个「父级是普通文件」的位置，读盘必抛。
     */
    @Test
    fun `读设置失败时闸口关闭且不记任何 reason`() = runBlocking {
        val blocker = java.io.File(tempFolder.root, "not_a_dir")
        blocker.writeText("x")
        val brokenFile = java.io.File(blocker, "settings.preferences_pb")
        val brokenStore = JsonStore(
            PreferenceDataStoreFactory.create(
                scope = CoroutineScope(Dispatchers.IO + SupervisorJob()),
            ) { brokenFile },
        )

        // 先显式打开，证明「关掉」是读失败造成的，而不是它本来就没开
        TelemetryService.setAnonymousEnabled(true)
        assertTrue(TelemetryService.isAnonymousEnabled())

        SettingsService.loadSettings(brokenStore)

        assertFalse(TelemetryService.isAnonymousEnabled())
        assertFalse(TelemetryService.isEnabled())

        // 闸口关着时上报：不发送、也不记任何 reason
        var sent = 0
        val sink = object : TelemetrySink {
            override fun send(
                eventName: String,
                props: Map<String, String>,
                numbers: Map<String, Int>,
                occurredAt: Long,
            ) {
                sent++
            }
        }
        TelemetryService.useSink(sink)
        TelemetryService.report("login_success", mapOf("method" to "email"))
        assertEquals(0, sent)
        assertTrue(TelemetryService.dropCounts().isEmpty())
    }

    /**
     * 登录渠道映射表：已知渠道→枚举值；**映射不到返回 null（不发）**。
     *
     * 为什么这条重要：发 `unknown` 之类未枚举值会被服务端整行拒（`props_value_not_allowed`），
     * 而客户端 `isAllowed()` 只认枚举——两端映射错成同一个错值时会一起绿，所以这里只锁
     * 「映射不到就不发」，枚举合法性另由 catalog 保证。
     */
    @Test
    fun `登录渠道映射表已知渠道有值且未知渠道不发`() {
        assertEquals("phone", LoginMethodTelemetry.loginMethodFor("phone_code"))
        assertEquals("phone", LoginMethodTelemetry.loginMethodFor("phone_password"))
        assertEquals("email", LoginMethodTelemetry.loginMethodFor("email_password"))
        assertEquals("wechat", LoginMethodTelemetry.loginMethodFor("wechat"))
        assertEquals("qq", LoginMethodTelemetry.loginMethodFor("qq"))
        assertEquals("huawei", LoginMethodTelemetry.loginMethodFor("huawei"))
        assertEquals(null, LoginMethodTelemetry.loginMethodFor("carrier_sms"))
        assertEquals(null, LoginMethodTelemetry.loginMethodFor(""))

        // 服务端枚举里没有的值，本地也造不出来
        LoginMethodTelemetry.TABLE.forEach { (_, value) ->
            assertTrue(
                "映射值「$value」不在服务端枚举内",
                value in listOf("phone", "email", "wechat", "qq", "huawei"),
            )
        }
    }

    @Test
    fun `login_success 走映射后才进 sink，未映射渠道不进`() {
        val sink = RecordingSink()
        wireSink(sink)

        val mapped = LoginMethodTelemetry.loginMethodFor("phone_code")
        assertNotNull(mapped)
        TelemetryService.report("login_success", mapOf("method" to mapped!!))

        val unmapped = LoginMethodTelemetry.loginMethodFor("carrier_sms")
        assertEquals(null, unmapped) // 调用方据此不发
        assertEquals(listOf("login_success"), sink.names)
    }

    @Test
    fun `默认不同意：装上通道也不发`() {
        // 默认值是 opt-in（false）。这条锁的是「不得用通道是否存在代表用户意愿」。
        TelemetryService.useSink(RecordingSink())
        assertFalse(TelemetryService.isAnonymousEnabled())
        assertFalse(TelemetryService.isEnabled())
        assertTrue(TelemetryService.isWired())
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
