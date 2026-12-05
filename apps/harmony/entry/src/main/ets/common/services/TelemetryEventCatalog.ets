/**
 * TelemetryEventCatalog —— 埋点事件名与 props 键的**唯一清单**（鸿蒙侧）。
 *
 * 与 `apps/android/.../data/telemetry/TelemetryEventCatalog.kt` 逐事件、逐键对齐，
 * 由 `apps/harmony/tools/check-parity.mjs` 第 6 项门禁校验（任一端多/少/拼错即红灯），
 * 服务端白名单 `server/supabase/migrations/20261205000000_telemetry_events.sql` 同源。
 *
 * **单一真源 = 迁移白名单导出的 `contracts/telemetry-events.json`**（本文件是手写载体）：
 * 第 8 项门禁把三者与这份 JSON 逐事件、逐 props 键、逐枚举值对齐。所以改事件 / 加枚举值的
 * 顺序是「改迁移 → `node tools/export-telemetry-catalog.mjs` 重新导出 → 再改两端 catalog」；
 * 只改两端会在这里红。别按本文件去反向改 JSON。
 * 事件最典型的失败不是崩溃，是「一端少发一个事件，三个月后才发现漏斗少一段」。
 *
 * 隐私红线：props 只允许本清单列出的键与值。禁 userId / phone / email / nickname /
 * height / weight / bodyFat / measurements / planId / sessionId / weight_kg / reps / sets /
 * duration / 任何系统设备标识（OAID/AAID/UDID/deviceId）/ 任何自由文本。
 * install_id 是每次安装随机生成的一次性标识，不是系统设备标识。
 *
 * 开关：默认关闭（服务端 telemetry_config.enabled = false 且客户端本地开关默认关）。
 * 隐私政策未终审前不上报——本文件只描述「允许上报什么」，不代表已开启上报。
 */

/** 单个 props 键的合法取值；`values` 为空表示该键按数值形状校验（如 exercise_count）。 */
export interface TelemetryPropSpec {
  key: string
  values: string[]
}

/** 单个事件的契约：事件名 + 允许的 props 键（空数组 = 该事件不带 props）。 */
export interface TelemetryEventSpec {
  name: string
  props: TelemetryPropSpec[]
}

export const TELEMETRY_EVENT_SPECS: TelemetryEventSpec[] = [
  { name: 'login_success', props: [{ key: 'method', values: ['phone', 'email', 'wechat', 'qq', 'huawei'] }] },
  { name: 'home_empty_state_shown', props: [] },
  { name: 'plan_enabled', props: [{ key: 'source', values: ['preset', 'goal', 'first_workout'] }] },
  { name: 'workout_started', props: [{ key: 'entry', values: ['home', 'plan', 'continue', 'first_workout'] }] },
  { name: 'workout_completed', props: [{ key: 'exercise_count', values: [] }] },
  { name: 'review_viewed', props: [] }
]

/** 全部事件名（顺序即清单顺序）。 */
export const TELEMETRY_EVENT_NAMES: string[] = [
  'login_success',
  'home_empty_state_shown',
  'plan_enabled',
  'workout_started',
  'workout_completed',
  'review_viewed'
]
