/**
 * 登录渠道 → 埋点 `login_success.method` 枚举值 的**唯一映射表**（鸿蒙侧）。
 *
 * 为什么单独成文件而不是在各 Provider 里写 switch：渠道枚举是服务端白名单（phone / email /
 * wechat / qq / huawei），两端各写一层 switch 就会出现「新增一个渠道时一端上报成功、一端被
 * 服务端 400」——这种不对称不会报错，只会让计数静默变少。
 * 安卓 `data/telemetry/LoginMethodTelemetry.kt` 是逐项同值的镜像，
 * `apps/harmony/tools/check-parity.mjs` 第 10 项比对两张表。
 *
 * **映射不到就不发**：返回空串表示「不上报这一条」，绝不发 unknown 之类未枚举值——
 * 那会被服务端整行拒掉（`props_value_not_allowed`）。
 */

/** 双端同表：`[渠道标识, 埋点枚举值]`。改这里必须同步安卓那一份与 contracts。 */
export const LOGIN_METHOD_TABLE: string[][] = [
  ['phone_code', 'phone'],
  ['phone', 'phone'],
  ['phone_password', 'phone'],
  ['email_password', 'email'],
  ['email', 'email'],
  ['wechat', 'wechat'],
  ['qq', 'qq'],
  ['huawei', 'huawei']
]

/**
 * 渠道标识 → 枚举值；映射不到返回 `''`（调用方据此**不上报**）。
 *
 * 不抛异常、不兜底成 'unknown'：埋点是旁路，宁可少一条也不能发一条必被拒的。
 */
export function loginMethodFor(channelId: string): string {
  for (let index = 0; index < LOGIN_METHOD_TABLE.length; index++) {
    if (LOGIN_METHOD_TABLE[index][0] === channelId) {
      return LOGIN_METHOD_TABLE[index][1]
    }
  }
  return ''
}
