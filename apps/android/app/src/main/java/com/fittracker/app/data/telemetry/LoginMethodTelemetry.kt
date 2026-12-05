package com.fittracker.app.data.telemetry

/**
 * 登录渠道 → 埋点 `login_success.method` 枚举值 的**唯一映射表**（安卓侧）。
 *
 * 为什么单独成文件：渠道枚举是服务端白名单（phone / email / wechat / qq / huawei），两端各写
 * 一层 switch 会出现「新增渠道时一端上报成功、一端 400」——这种不对称不报错，只让计数静默变少。
 * 鸿蒙 `common/telemetry/LoginMethodTelemetry.ets` 是逐项同值的镜像，
 * `apps/harmony/tools/check-parity.mjs` 第 10 项比对两张表。
 *
 * **映射不到就不发**：返回 null 表示「不上报这一条」，绝不发 unknown 之类未枚举值。
 */
object LoginMethodTelemetry {

    /** 双端同表：`渠道标识 to 埋点枚举值`。改这里必须同步鸿蒙那一份与 contracts。 */
    val TABLE: List<Pair<String, String>> = listOf(
        "phone_code" to "phone",
        "phone" to "phone",
        "phone_password" to "phone",
        "email_password" to "email",
        "email" to "email",
        "wechat" to "wechat",
        "qq" to "qq",
        "huawei" to "huawei",
    )

    /** 渠道标识 → 枚举值；映射不到返回 null（调用方据此**不上报**）。 */
    fun loginMethodFor(channelId: String): String? =
        TABLE.firstOrNull { it.first == channelId }?.second
}
