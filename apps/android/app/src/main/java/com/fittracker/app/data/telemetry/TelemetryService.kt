package com.fittracker.app.data.telemetry

import android.util.Log
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

/**
 * 埋点上报层（Android 侧）。**默认关闭，端点未就绪时不发任何字节**。
 *
 * 与 [TelemetryEventCatalog] 的分工：catalog 是「允许上报什么」的唯一清单（纯常量，由
 * `apps/harmony/tools/check-parity.mjs` 第 6 项三方校验 + 第 8 项对齐
 * `contracts/telemetry-events.json`），本文件只负责「怎么送出去」。因此这里**不声明任何事件名**——
 * 调用点直接写事件名字面量，由 [isAllowed] 按 catalog 校验；拼错、多传键、传了白名单外的枚举值，
 * 都会在上报前被丢弃。
 *
 * 丢弃**不再静默**：每条丢弃按 reason 落本地计数（见 [TelemetryDropReason] 与 [dropCounts]），
 * 四类本地校验 + 两类通道回执。为什么必须计数：丢弃是静默的，没有计数时「安卓少发一个事件」
 * 只能靠人肉比对漏斗；有计数就能直接读出「哪一类因为什么被丢了多少条」。计数只在内存里
 * （不落盘、不上报），进程重启归零——它是诊断量，不是业务数据。
 *
 * 为什么现在不接网络：
 * - 服务端 `telemetry_config.enabled` 默认 false（隐私政策未终审），此时写入会被触发器丢弃；
 * - 客户端开关同口径默认关，且 HTTP 端点尚未交付。
 * 故 [sink] 默认 null = 关闭。交付端点后只需在启动位置调一次
 * `TelemetryService.useSink(HttpTelemetrySink(...))`，调用点一行都不用改。
 * 届时 sink 只多做两件事：把 HTTP 状态码交给 [noteHttpStatus]（4xx 记 `http_4xx`、其余非 2xx
 * 记 `http_error`），以及按 [isRetryableStatus] 决定是否重发——4xx 一律不重发。
 * 两条都必须吞异常：埋点是旁路，任何失败都不得冒泡到调用点（不弹窗、不阻断、不影响登录与训练）。
 *
 * 隐私红线（与 catalog 同一份）：props 只允许清单里的键与值；不得携带 userId / phone / email /
 * nickname / 身高体重 / planId / sessionId / 组次重量 / 任何系统设备标识 / 自由文本。
 */
interface TelemetrySink {
    /**
     * 交付一条事件。枚举型值在 [props]（字符串），数值型值在 [numbers]（真数字）。
     *
     * 两条通道对应服务端的两种校验：枚举值按白名单比对，数值按 `jsonb_typeof = number`
     * 加区间。通道实现负责把两者合成同一个 `props` 对象（见 [TelemetryService.buildTelemetryPayload]），
     * **不得把数字转成字符串**（服务端会整行拒掉）。
     */
    fun send(eventName: String, props: Map<String, String>, numbers: Map<String, Int>, occurredAt: Long)
}

/**
 * 丢弃原因。四个本地校验类 + 两个通道回执类，逐条与鸿蒙侧 `TELEMETRY_DROP_*` 同值。
 *
 * 分成两类是为了分得清责任：本地四类 = 我们的调用点写错了；`http_4xx` = 请求被对面拒绝
 * （payload / 鉴权 / 路径），重发无用；`http_error` = 对面挂了或网络不通，可重发。
 */
enum class TelemetryDropReason(val code: String) {
    /** 事件名不在 catalog 里（拼错、或删了 catalog 条目忘了改调用点）。 */
    UNKNOWN_EVENT("unknown_event"),

    /** prop 键不在该事件的声明里（传了 catalog 没有的键）。 */
    UNKNOWN_PROP_KEY("unknown_prop_key"),

    /** prop 值不在声明的枚举里（白名单内的键、白名单外的值）。 */
    ENUM_VALUE_OUT_OF_RANGE("enum_value_out_of_range"),

    /** 其余 props 形状问题（最常见：事件声明不带 props，却传了 props）。 */
    OTHER_PROPS("other_props"),

    /** HTTP 4xx：客户端错误，重发也不会有不同结果，**不重试**。 */
    HTTP_4XX("http_4xx"),

    /** 其余失败（5xx / 网络不可达 / 超时），与 4xx 分开计数。 */
    HTTP_ERROR("http_error"),
}

object TelemetryService {

    private const val TAG = "Telemetry"

    /**
     * 上报通道。null = 关闭（默认）。
     *
     * 刻意不用「enabled + sink」两个开关：两个布尔量会组合出「enabled 但没通道」这种半开状态，
     * 判断点写错就静默失效。一个可空通道就是唯一真源。
     */
    private var sink: TelemetrySink? = null

    /** 已上报过的「一次性」事件名（见 [reportOnce]），避免每次刷新都重复发。 */
    private val reportedOnce = mutableSetOf<String>()

    /** 本地丢弃计数（内存态，进程内累加）。 */
    private val dropCounters = linkedMapOf<TelemetryDropReason, Int>()

    /**
     * 用户的「匿名使用数据」同意（镜像自 [SettingsService.anonymousData]，默认 false = 不同意）。
     *
     * **与 sink 是两件事**：sink 存在 = 有通道可送；本开关 = 用户同意送。两个都成立才会发。
     * 不能拿 `sink != null` 代表用户意愿——那等于「装上通道就无视用户开关」。
     */
    private var anonymousEnabled = false

    /** 交付状态：已注入通道（**仍不代表对端可达**，通道实现负责真正的投递）。 */
    const val DELIVERY_WIRED = "wired"

    /** 交付状态：未接线。本轮不实现 HttpTelemetrySink，此时只能证明本地计数。 */
    const val DELIVERY_NOT_WIRED = "not_wired"

    /** 通道是否已接线（只看「有没有通道」，不看用户同意）。 */
    fun isWired(): Boolean = sink != null

    /** 是否**真的会发**：有通道 且 用户同意。两个条件缺一都不发。 */
    fun isEnabled(): Boolean = sink != null && anonymousEnabled

    /** 用户的「匿名使用数据」同意（默认 false；由设置服务在读写设置时镜像进来）。 */
    fun isAnonymousEnabled(): Boolean = anonymousEnabled

    /**
     * 设置用户同意。默认 false —— 用户不开就什么都不发（opt-in）。
     *
     * 调用点只有设置服务（读设置 / 写开关）与测试；这样「界面上的开关」与「真的发不发」
     * 是同一份值，不会出现「关了还在发」。
     */
    fun setAnonymousEnabled(enabled: Boolean) {
        anonymousEnabled = enabled
    }

    /**
     * 交付状态。[DELIVERY_NOT_WIRED] 时**一切「已发出 / 没发出」的结论都不成立**——
     * [report] 会在第一行早返回，能证明的只有本地计数。
     */
    fun deliveryState(): String = if (sink == null) DELIVERY_NOT_WIRED else DELIVERY_WIRED

    /**
     * 断言「真的会走到通道」。sink 未接线时抛错，让依赖投递的断言显式红，而不是真空通过。
     *
     * 为什么必须有这道守卫：[isEnabled] 就是 `sink != null`，未接线时 [report] 直接早返回，
     * 于是「开关关闭 → 零上报」这类用例**永远为真**——它证明的只是早返回，不是投递。
     * 写测试时把「本地计数」与「是否已投递」分开：前者不需要通道，后者必须先在调用点过这道守卫。
     */
    fun requireWiredSink() {
        check(sink != null) {
            "[telemetry] sink 未接线（$DELIVERY_NOT_WIRED）：该断言只能证明本地计数，不能证明已投递；" +
                "本轮不实现 HttpTelemetrySink，不得把零上报当投递证据"
        }
    }

    /** 注入通道；传 null 即关闭。计数不随通道重置（它统计的是本进程发生过什么）。 */
    fun useSink(next: TelemetrySink?) {
        sink = next
        reportedOnce.clear()
    }

    /**
     * 上报一个事件。关闭状态、事件名不在清单、props 越界时静默丢弃。
     *
     * 值分两条通道：[props] 是枚举型（字符串），[numbers] 是数值型（真数字）。
     * 为什么要分开：契约里 `workout_completed.exercise_count` 是 **integer**，服务端按
     * `jsonb_typeof(v_value) <> 'number'` 校验，发成 `"5"` 会被硬拒 400；字符串字段一律按枚举
     * 比对。两条通道让类型在编译期就分开，不必靠调用方自觉。
     *
     * 不抛异常：埋点是旁路，任何校验失败都不该影响用户正在做的事。
     */
    fun report(
        eventName: String,
        props: Map<String, String> = emptyMap(),
        numbers: Map<String, Int> = emptyMap(),
    ) {
        val current = sink ?: return
        if (!anonymousEnabled) {
            // 用户没同意：直接不发。**不记任何 reason**——没有请求、没有坏载荷、也不是投递失败，
            // 记成任何一类都会污染「谁被拒了」的读数。要判断是不是被闸口挡住，读
            // isAnonymousEnabled()；要分辨两种零上报，靠发送条数而不是计数。
            return
        }
        val reason = classify(eventName, props, numbers)
        if (reason != null) {
            recordDrop(reason)
            Log.w(TAG, "dropped event $eventName reason=${reason.code} count=${dropCount(reason)}")
            return
        }
        current.send(eventName, props, numbers, System.currentTimeMillis())
    }

    /** 同一进程内最多上报一次（用于「卡片露出一次」这类语义）。 */
    fun reportOnce(
        eventName: String,
        props: Map<String, String> = emptyMap(),
        numbers: Map<String, Int> = emptyMap(),
    ) {
        if (!reportedOnce.add(eventName)) return
        report(eventName, props, numbers)
    }

    /** 按 catalog 校验（外部调用点 / 单测用）：true = 可以上报。 */
    fun isAllowed(
        eventName: String,
        props: Map<String, String>,
        numbers: Map<String, Int> = emptyMap(),
    ): Boolean = classify(eventName, props, numbers) == null

    /** 记一条丢弃。sink 自己拦下的（例如它认为 payload 不合规）也走这里，保证「所有丢弃都有计数」。 */
    fun recordDrop(reason: TelemetryDropReason) {
        dropCounters[reason] = dropCount(reason) + 1
    }

    /** 某个 reason 的累计丢弃数。 */
    fun dropCount(reason: TelemetryDropReason): Int = dropCounters[reason] ?: 0

    /** 计数快照（给调试页 / 日志 / 单测读；返回副本，外部改不动内部）。 */
    fun dropCounts(): Map<TelemetryDropReason, Int> = dropCounters.toMap()

    /** 一行可读摘要（只列非零项；全零时给出「无丢弃」而不是空串）。 */
    fun dropSummary(): String {
        val parts = TelemetryDropReason.values().asList()
            .mapNotNull { reason -> dropCount(reason).takeIf { it > 0 }?.let { "${reason.code}=$it" } }
        return if (parts.isEmpty()) "无丢弃" else parts.joinToString(" ")
    }

    /** 清空计数（单测用；进程重启本来就会归零）。 */
    fun resetDropCounts() {
        dropCounters.clear()
    }

    /**
     * 记一条通道回执。**4xx 与其它失败分开计数**：4xx 说明请求本身有问题（事件名 / payload /
     * 鉴权），重发不会有不同结果，故记 [TelemetryDropReason.HTTP_4XX] 且 [isRetryableStatus]
     * 返回 false；5xx / 网络不可达记 [TelemetryDropReason.HTTP_ERROR]，可重发。
     *
     * 本方法不抛、不返回、不触碰 UI。2xx 直接返回（成功不计丢弃）。
     */
    fun noteHttpStatus(statusCode: Int) {
        when {
            statusCode in 200..299 -> return
            statusCode in 400..499 -> recordDrop(TelemetryDropReason.HTTP_4XX)
            else -> recordDrop(TelemetryDropReason.HTTP_ERROR)
        }
    }

    /**
     * 该状态码是否值得重发。
     *
     * 4xx = false（重发不会有不同结果）；0 = 本地网络错误，可重发；其余（5xx / 未知）= true。
     */
    fun isRetryableStatus(statusCode: Int): Boolean = statusCode !in 400..499

    /**
     * 组装一条上报体（PostgREST 单条对象，字段名见迁移头注）。
     *
     * **无 props 的事件必须整条省略 `props` 字段**，不能发 `[]`：
     * 服务端触发器按 `jsonb_typeof(new.props)` 校验，`[]` 的类型是 `array` 而不是 `object`，
     * 整行会被 `telemetry_reject('props_not_object')` 拒掉——而客户端 [isAllowed] 只判
     * 「声明不带 props 时不许传 props」，`[]` 在本地是**放行**的，本地看起来一切正常。
     * 两端同口径（鸿蒙 `buildPayload`），由 [TelemetryServiceTest] 锁住。
     *
     * 身份字段由调用方给：本层是纯函数，不读设备、不读设置，才能被单测逐字断言。
     * 时间戳用手写 UTC 格式化（`minSdk = 24` 不引 `java.time`，同 `StatsDashboardService` 口径），
     * 位数固定到毫秒，与鸿蒙 `Date.toISOString()` 同形。
     */
    fun buildTelemetryPayload(
        eventName: String,
        props: Map<String, String>,
        occurredAt: Long,
        installId: String,
        platform: String,
        appVersion: String,
        numbers: Map<String, Int> = emptyMap(),
    ): String {
        val body = StringBuilder("{")
            .append("\"event_name\":").append(quote(eventName))
            .append(",\"occurred_at\":").append(quote(isoUtc(occurredAt)))
            .append(",\"install_id\":").append(quote(installId))
            .append(",\"platform\":").append(quote(platform))
            .append(",\"app_version\":").append(quote(appVersion))
        if (props.isNotEmpty() || numbers.isNotEmpty()) {
            body.append(",\"props\":{")
            // 枚举型发字符串，数值型发**真数字**（不带引号）：服务端按 jsonb_typeof 校验，
            // `"5"` 是 string，整行会被拒。
            val encoded = props.entries.map { (key, value) -> quote(key) + ":" + quote(value) } +
                numbers.entries.map { (key, value) -> quote(key) + ":" + value.toString() }
            body.append(encoded.joinToString(","))
            body.append("}")
        }
        return body.append("}").toString()
    }

    /** JSON 字符串字面量（转义引号 / 反斜杠 / 控制符）。 */
    private fun quote(value: String): String = "\"" + value
        .replace("\\", "\\\\")
        .replace("\"", "\\\"")
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t") + "\""

    /** `yyyy-MM-ddTHH:mm:ss.SSSZ`（UTC，恒定毫秒 3 位，与鸿蒙 `toISOString()` 同形）。 */
    private fun isoUtc(epochMillis: Long): String {
        val calendar = Calendar.getInstance(TimeZone.getTimeZone("UTC"), Locale.US)
        calendar.timeInMillis = epochMillis
        return String.format(
            Locale.US,
            "%04d-%02d-%02dT%02d:%02d:%02d.%03dZ",
            calendar.get(Calendar.YEAR),
            calendar.get(Calendar.MONTH) + 1,
            calendar.get(Calendar.DAY_OF_MONTH),
            calendar.get(Calendar.HOUR_OF_DAY),
            calendar.get(Calendar.MINUTE),
            calendar.get(Calendar.SECOND),
            calendar.get(Calendar.MILLISECOND),
        )
    }

    /**
     * 按 catalog 分类一条事件：null = 合规；否则返回原因。
     *
     * 判定顺序即优先级：事件名 → 「事件声明不带 props」→ 逐条 prop 的键 → 逐条 prop 的值。
     * 顺序会决定一处错误被记成哪一类，故写死在这里（而不是散在调用点）。
     */
    private fun classify(
        eventName: String,
        props: Map<String, String>,
        numbers: Map<String, Int>,
    ): TelemetryDropReason? {
        val spec = TelemetryEventCatalog.EVENT_SPECS.firstOrNull { it.name == eventName }
            ?: return TelemetryDropReason.UNKNOWN_EVENT
        // 事件声明不带 props 时传了 props：不是「键未知」，是形状不对（常见于复制了别的调用点）。
        if ((props.isNotEmpty() || numbers.isNotEmpty()) && spec.props.isEmpty()) {
            return TelemetryDropReason.OTHER_PROPS
        }
        // 同一个键不许同时出现在两条通道里（合成 JSON 时后者会静默覆盖前者）。
        if (props.keys.any { numbers.containsKey(it) }) return TelemetryDropReason.OTHER_PROPS
        for ((key, value) in props) {
            val allowed = spec.props.firstOrNull { it.key == key }
                ?: return TelemetryDropReason.UNKNOWN_PROP_KEY
            if (allowed.values.isEmpty()) {
                // 数值型键（如 exercise_count）必须走 numbers：发成字符串会被服务端按
                // `jsonb_typeof <> 'number'` 拒掉，本地先判成其他 props 问题。
                return TelemetryDropReason.OTHER_PROPS
            }
            if (!allowed.values.contains(value)) return TelemetryDropReason.ENUM_VALUE_OUT_OF_RANGE
        }
        for ((key, value) in numbers) {
            val allowed = spec.props.firstOrNull { it.key == key }
                ?: return TelemetryDropReason.UNKNOWN_PROP_KEY
            // 枚举型键不许改走数值通道（会变成 number，服务端按枚举比对必然失败）。
            if (allowed.values.isNotEmpty()) return TelemetryDropReason.OTHER_PROPS
            if (value < 0) return TelemetryDropReason.OTHER_PROPS
        }
        return null
    }
}
