package com.fittracker.app.data.telemetry

/**
 * 埋点上报层（Android 侧）。**默认关闭，端点未就绪时不发任何字节**。
 *
 * 与 [TelemetryEventCatalog] 的分工：catalog 是「允许上报什么」的唯一清单（纯常量，由
 * `apps/harmony/tools/check-parity.mjs` 第 6 项三方校验），本文件只负责「怎么送出去」。
 * 因此这里**不声明任何事件名**——调用点直接写事件名字面量，由 [isAllowed] 按 catalog 校验；
 * 拼错、多传键、传了白名单外的枚举值，都会在上报前被丢弃。
 *
 * 为什么现在不接网络：
 * - 服务端 `telemetry_config.enabled` 默认 false（隐私政策未终审），此时写入会被触发器丢弃；
 * - 客户端开关同口径默认关，且 HTTP 端点尚未交付。
 * 故 [sink] 默认 null = 关闭。交付端点后只需在启动位置调一次
 * `TelemetryService.useSink(HttpTelemetrySink(...))`，调用点一行都不用改。
 *
 * 隐私红线（与 catalog 同一份）：props 只允许清单里的键与值；不得携带 userId / phone / email /
 * nickname / 身高体重 / planId / sessionId / 组次重量 / 任何系统设备标识 / 自由文本。
 */
interface TelemetrySink {
    fun send(eventName: String, props: Map<String, String>, occurredAt: Long)
}

object TelemetryService {

    /**
     * 上报通道。null = 关闭（默认）。
     *
     * 刻意不用「enabled + sink」两个开关：两个布尔量会组合出「enabled 但没通道」这种半开状态，
     * 判断点写错就静默失效。一个可空通道就是唯一真源。
     */
    private var sink: TelemetrySink? = null

    /** 已上报过的「一次性」事件名（见 [reportOnce]），避免每次刷新都重复发。 */
    private val reportedOnce = mutableSetOf<String>()

    /** 当前是否会上报（UI/单测可读，便于断言「默认关闭」这条不变量）。 */
    fun isEnabled(): Boolean = sink != null

    /** 注入通道；传 null 即关闭。 */
    fun useSink(next: TelemetrySink?) {
        sink = next
        reportedOnce.clear()
    }

    /**
     * 上报一个事件。关闭状态、事件名不在清单、props 越界时静默丢弃。
     *
     * 不抛异常：埋点是旁路，任何校验失败都不该影响用户正在做的事。
     */
    fun report(eventName: String, props: Map<String, String> = emptyMap()) {
        val current = sink ?: return
        if (!isAllowed(eventName, props)) return
        current.send(eventName, props, System.currentTimeMillis())
    }

    /** 同一进程内最多上报一次（用于「卡片露出一次」这类语义）。 */
    fun reportOnce(eventName: String, props: Map<String, String> = emptyMap()) {
        if (!reportedOnce.add(eventName)) return
        report(eventName, props)
    }

    /**
     * 按 catalog 校验：事件名必须存在；事件声明不带 props 时一条都不许传；
     * 每个键必须在声明里、值必须落在枚举内（`values` 为空表示按数值形状校验，本层不拦）。
     */
    fun isAllowed(eventName: String, props: Map<String, String>): Boolean {
        val spec = TelemetryEventCatalog.EVENT_SPECS.firstOrNull { it.name == eventName } ?: return false
        if (props.isNotEmpty() && spec.props.isEmpty()) return false
        return props.all { (key, value) ->
            val allowed = spec.props.firstOrNull { it.key == key } ?: return@all false
            allowed.values.isEmpty() || allowed.values.contains(value)
        }
    }
}
