#!/usr/bin/env node
// 双端对等校验：把「两端要同步」从口号变成可检查的约束。
//
// 为什么需要它：鸿蒙 19 个注册页、安卓 20 个 Screen 目录，跑同一套业务，但 apps/android/
// 下此前零份 .md——「一端做了、另一端没做」类缺陷单看一端看不出来。本脚本校验六件事：
//   1. main_pages.json 的每个注册页，必须出现在 dual-platform-parity.md 的对等清单里
//   2. 安卓 screens/ 下每个目录，必须在清单里有对应行，或在豁免表里
//   3. 安卓 applicationId 必须等于鸿蒙 bundleName（上架身份统一）
//   4. 豁免表每条都要写「理由」与「复核方式」——空白豁免等于没写
//   5. 头像色键配色：AvatarTint.ets 的 15 个字面色值 vs ProfileScreen.kt avatarTintOf 的 15 个
//      Color（按 ARGB 语义逐键逐值比对）。覆盖 5 个具名键；默认翡翠键走 PrototypeTokens /
//      FtColor 两条 token 路径，本轮不覆盖——别把这条门禁读成「头像配色全量守恒」
//   6. 埋点事件契约三方一致：服务端白名单（迁移 SQL）↔ 鸿蒙 TelemetryEventCatalog.ets ↔
//      安卓 TelemetryEventCatalog.kt 的事件名集合、props 键集合、枚举取值集合。
//      事件最典型的失败不是崩溃，是「安卓端少发一个事件，三个月后才发现漏斗少一段」。
//   7. 首练卡固定动作集合：鸿蒙 FirstWorkoutPlanService.ets 与安卓 FirstWorkoutPlanService.kt
//      的 exerciseId 列表逐项逐序一致，且每个 id 都在内容库种子里真实存在。
//      为什么必须盯：两端各写一套 id 列表就是这个门禁立项的原因——名字可改、id 不改，
//      任何一端少一个 / 拼错一个，首练卡会静默缩水（用户看到 3 个动作而不是 4 个）。
//  10. 登录渠道 → 埋点 method 枚举值的映射表双端同值：新增渠道时一端上报成功、一端被服务端
//      400 是不对称失败，不会报错，只会让漏斗分母静默变小。
//   9. 隐私政策与实际事件清单一致：政策里的「使用行为统计」事件表必须与契约**同集**
//      （政策列了却没实现 = 对用户承诺了不存在的采集；实现了却没列 = 上线即违规）。
//      为什么必须门禁：政策是用户签认的文本，埋点清单是代码，两边靠人盯必然漂。
//   8. 埋点契约单一真源：contracts/telemetry-events.json ↔ 服务端白名单 ↔ 两端 catalog
//      逐事件、逐 props 键、逐枚举值一致。第 6 项管「三方互相对齐」，本项管「都对得上那份
//      生成物」——JSON 是客户端做发送前自校验的依据，它一旦滞后于 SQL，客户端就会按旧清单
//      丢事件，而第 6 项仍然是绿的（SQL 与两端都被同步改过、只是忘了重新导出）。
//
// 规则说明见 docs/process/dual-platform-parity.md。
// 运行：node tools/check-parity.mjs（cwd 任意，路径由本文件位置推导）

import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { emitCountLine, isDirectRun as isDirectInvocation } from './gate-cli.mjs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const selfDir = dirname(fileURLToPath(import.meta.url))
const appRoot = resolve(selfDir, '..')
const repoRoot = resolve(selfDir, '..', '..', '..')

const PARITY_DOC = resolve(repoRoot, 'docs/process/dual-platform-parity.md')
const MAIN_PAGES = resolve(appRoot, 'entry/src/main/resources/base/profile/main_pages.json')
const ANDROID_SCREENS = resolve(repoRoot, 'apps/android/app/src/main/java/com/fittracker/app/ui/screens')
const ANDROID_GRADLE = resolve(repoRoot, 'apps/android/app/build.gradle.kts')
const HARMONY_APP = resolve(appRoot, 'AppScope/app.json5')
const HARMONY_AVATAR_TINT = resolve(
  appRoot,
  'entry/src/main/ets/features/pencil/components/AvatarTint.ets'
)
const ANDROID_PROFILE_SCREEN = resolve(
  repoRoot,
  'apps/android/app/src/main/java/com/fittracker/app/ui/screens/profile/ProfileScreen.kt'
)
const TELEMETRY_SQL = resolve(
  repoRoot,
  'server/supabase/migrations/20261205000000_telemetry_events.sql'
)
const HARMONY_TELEMETRY = resolve(
  appRoot,
  'entry/src/main/ets/common/services/TelemetryEventCatalog.ets'
)
const ANDROID_TELEMETRY = resolve(
  repoRoot,
  'apps/android/app/src/main/java/com/fittracker/app/data/telemetry/TelemetryEventCatalog.kt'
)
const HARMONY_FIRST_WORKOUT = resolve(
  appRoot,
  'entry/src/main/ets/shared/services/FirstWorkoutPlanService.ets'
)
const ANDROID_FIRST_WORKOUT = resolve(
  repoRoot,
  'apps/android/app/src/main/java/com/fittracker/app/data/service/FirstWorkoutPlanService.kt'
)
/** 内容库种子（双端内容的唯一源：安卓资产由 tools/sync-content-to-android.mjs 从这里生成）。 */
const CONTENT_SEED_EXERCISES = resolve(appRoot, 'content/exercises/exercises.zh-CN.jsonl')
/** 隐私政策（用户签认的文本）：其中的行为统计事件表必须与契约同集。 */
const POLICY_FILES = [
  ['鸿蒙政策', resolve(appRoot, 'entry/src/main/resources/rawfile/legal/privacy-policy.txt')],
  ['安卓政策（中文）', resolve(repoRoot, 'apps/android/app/src/main/assets/legal/privacy-policy.txt')],
  ['安卓政策（英文）', resolve(repoRoot, 'apps/android/app/src/main/assets/legal/privacy-policy.en.txt')],
  ['政策主真源', resolve(repoRoot, 'docs/legal/privacy-policy.md')]
]
const HARMONY_LOGIN_METHOD = resolve(appRoot, 'entry/src/main/ets/common/telemetry/LoginMethodTelemetry.ets')
const ANDROID_LOGIN_METHOD = resolve(
  repoRoot,
  'apps/android/app/src/main/java/com/fittracker/app/data/telemetry/LoginMethodTelemetry.kt'
)
/** 跨端埋点契约（生成物）：`node tools/export-telemetry-catalog.mjs` 从迁移白名单导出。 */
const TELEMETRY_CONTRACT = resolve(repoRoot, 'contracts/telemetry-events.json')

function fail(message) {
  throw new Error(`[dual-platform] ${message}`)
}

/**
 * 按 `|` 切分表格行并去首尾空白。
 * 必须处理 `\|` 转义——markdown 表格里写 grep 模式（如 `grep 'a\|b'`）是合法写法，
 * 简单 split('|') 会把整行切碎，导致该行被列数判据静默丢弃（实测漏掉过一条豁免）。
 */
function splitRow(line) {
  const cells = []
  let current = ''
  for (let i = 0; i < line.length; i += 1) {
    const char = line[i]
    if (char === '\\' && line[i + 1] === '|') {
      current += '|'
      i += 1
      continue
    }
    if (char === '|') {
      cells.push(current.trim())
      current = ''
      continue
    }
    current += char
  }
  cells.push(current.trim())
  if (cells.length > 0 && cells[0] === '') cells.shift()
  if (cells.length > 0 && cells[cells.length - 1] === '') cells.pop()
  return cells
}

/** 去掉反引号与两端空白。 */
function clean(text) {
  return text.replace(/^`+|`+$/g, '').trim()
}

/** 头像配色的具名色键（不含空串默认翡翠键）：与 AvatarTint.ets 的 5 个 if 分支同口径。 */
const AVATAR_TINT_KEYS = ['gold', 'sky', 'rose', 'violet', 'amber']
/** 每个色键的三个色值字段。 */
const AVATAR_TINT_FIELDS = ['fill', 'text', 'border']
/** 预期字面色值总数：5 键 × 3 值。 */
const EXPECTED_TINT_VALUES = AVATAR_TINT_KEYS.length * AVATAR_TINT_FIELDS.length

/**
 * 归一成 8 位大写 ARGB（`#AARRGGBB`）。
 * 鸿蒙侧 `#RRGGBB` 视为不透明，补 `FF` 前缀；已是 8 位的 `#AARRGGBB` 原样保留。
 * 安卓 `Color(0xAARRGGBB)` 取 hex 后走同一函数，双端才可比。
 */
function normalizeArgb(value) {
  const hex = String(value).replace(/^#/, '').replace(/^0x/i, '').toUpperCase()
  return hex.length === 6 ? `#FF${hex}` : `#${hex}`
}

/**
 * 解析鸿蒙 `AvatarTint.ets` 的 5 个具名色键配色。
 *
 * 只认 `if (key === 'gold') { return { fill: '#..', text: '#..', border: '#..' } }` 这一种写法；
 * 结构被重构成 switch/Map 时正则失配 → `valueCount` 不达 15，由 checkAvatarTintParity 判红
 * （「解析欠量即红」是这条门禁的硬前提，不是实现细节）。
 *
 * @param {string} text
 * @returns {{tints: Record<string, {fill: string, text: string, border: string}>, valueCount: number}}
 */
export function parseHarmonyAvatarTints(text) {
  const pattern =
    /if\s*\(\s*key\s*===\s*['"]([A-Za-z]+)['"]\s*\)\s*\{\s*return\s*\{\s*fill:\s*['"](#[0-9A-Fa-f]{6,8})['"]\s*,\s*text:\s*['"](#[0-9A-Fa-f]{6,8})['"]\s*,\s*border:\s*['"](#[0-9A-Fa-f]{6,8})['"]/g
  const tints = {}
  let valueCount = 0
  for (const match of text.matchAll(pattern)) {
    tints[match[1]] = {
      fill: normalizeArgb(match[2]),
      text: normalizeArgb(match[3]),
      border: normalizeArgb(match[4])
    }
    valueCount += AVATAR_TINT_FIELDS.length
  }
  return { tints, valueCount }
}

/**
 * 解析安卓 `ProfileScreen.kt` 里 `avatarTintOf` 的 5 个 when 分支。
 *
 * 只认 `"gold" -> AvatarTint(Color(0xAARRGGBB), Color(..), Color(..))`。
 * 同鸿蒙侧：匹配不足由 checkAvatarTintParity 判红，不允许静默通过。
 *
 * @param {string} text
 * @returns {{tints: Record<string, {fill: string, text: string, border: string}>, valueCount: number}}
 */
export function parseAndroidAvatarTints(text) {
  const pattern =
    /"([A-Za-z]+)"\s*->\s*AvatarTint\(\s*Color\(\s*0x([0-9A-Fa-f]{8})\s*\)\s*,\s*Color\(\s*0x([0-9A-Fa-f]{8})\s*\)\s*,\s*Color\(\s*0x([0-9A-Fa-f]{8})\s*\)\s*\)/g
  const tints = {}
  let valueCount = 0
  for (const match of text.matchAll(pattern)) {
    tints[match[1]] = {
      fill: normalizeArgb(match[2]),
      text: normalizeArgb(match[3]),
      border: normalizeArgb(match[4])
    }
    valueCount += AVATAR_TINT_FIELDS.length
  }
  return { tints, valueCount }
}

/**
 * 头像配色双端比对（第 5 项校验）。
 *
 * 顺序即承诺：
 *   1. 先断言「解析恰好 5 键 / 15 值」——欠量或超量一律红：正则失配会让门禁退化成永远通过的
 *      no-op，比色值漂移本身更危险；
 *   2. 再做键集合双向相等——只从鸿蒙遍历到安卓会漏掉「安卓单端新增色键」；
 *   3. 最后逐键逐值按 ARGB 比，差异直接点名键与字段。
 *
 * @param {{tints: Record<string, object>, valueCount: number}} harmony
 * @param {{tints: Record<string, object>, valueCount: number}} android
 * @returns {string[]} findings
 */
export function checkAvatarTintParity(harmony, android) {
  const findings = []
  const harmonyKeys = Object.keys(harmony.tints)
  const androidKeys = Object.keys(android.tints)

  const describeMiss = (side, parsed, keys) =>
    `${side}解析出 ${keys.length} 键 / ${parsed.valueCount} 值，预期 ${AVATAR_TINT_KEYS.length} 键 / ` +
    `${EXPECTED_TINT_VALUES} 值——解析异常，门禁可能已失效（源码结构变了？先修解析再谈色值一致）`

  if (
    harmonyKeys.length !== AVATAR_TINT_KEYS.length ||
    harmony.valueCount !== EXPECTED_TINT_VALUES
  ) {
    findings.push(describeMiss('AvatarTint.ets 头像配色', harmony, harmonyKeys))
  }
  if (
    androidKeys.length !== AVATAR_TINT_KEYS.length ||
    android.valueCount !== EXPECTED_TINT_VALUES
  ) {
    findings.push(describeMiss('ProfileScreen.kt avatarTintOf ', android, androidKeys))
  }

  for (const key of harmonyKeys) {
    if (!Object.prototype.hasOwnProperty.call(android.tints, key)) {
      findings.push(`头像色键「${key}」只在鸿蒙侧存在，安卓 avatarTintOf 缺该分支`)
    }
  }
  for (const key of androidKeys) {
    if (!Object.prototype.hasOwnProperty.call(harmony.tints, key)) {
      findings.push(`头像色键「${key}」只在安卓侧存在，鸿蒙 AvatarTint.ets 缺该分支`)
    }
  }

  for (const key of harmonyKeys) {
    if (!Object.prototype.hasOwnProperty.call(android.tints, key)) continue
    for (const field of AVATAR_TINT_FIELDS) {
      const harmonyValue = harmony.tints[key][field]
      const androidValue = android.tints[key][field]
      if (harmonyValue !== androidValue) {
        findings.push(
          `头像色值漂移：键「${key}」的 ${field} 鸿蒙 ${harmonyValue} ≠ 安卓 ${androidValue}`
        )
      }
    }
  }

  return findings
}

// ── 埋点事件契约（第 6 项） ─────────────────────────────────────────────────
//
// 三方同源：服务端白名单（迁移 SQL 的 telemetry_known_events / _props_allowlist /
// _prop_values 三个函数）、鸿蒙目录、安卓目录。任一端多、少、拼错都判红。
// 为什么连服务端一起比：只比两端时，两端同时删掉同一个事件仍是绿的——那就白设了。
//
// 解析全部按「一行一个事件」的固定写法做；写法被重排导致解析欠量时，
// 比对会以「某侧解析出 0 个事件」或键集合不等的形式判红，不会静默通过。

/** 把 SQL 里 `array['a', 'b']` / `array[]::text[]` 的引号字面量取出。 */
function parseSqlTextArray(body) {
  const values = []
  for (const match of String(body).matchAll(/'([^']*)'/g)) values.push(match[1])
  return values
}

/**
 * 解析鸿蒙 `TelemetryEventCatalog.ets`。
 * 认的写法是「一行一个事件」：`{ name: 'x', props: [{ key: 'k', values: ['a', 'b'] }] }`，
 * 无 props 写 `props: []`。逐行解析（不是跨行匹配）——跨行非贪心正则会在内层 `]` 处截断，
 * 把 props 键漏掉；漏掉后本条门禁会以「鸿蒙缺键」判红，不会静默通过。
 *
 * @param {string} text
 * @returns {Map<string, Map<string, string[]>>} 事件名 → (props 键 → 允许值)
 */
export function parseHarmonyTelemetry(text) {
  const events = new Map()
  for (const line of text.split(/\r?\n/)) {
    const nameMatch = line.match(/\{\s*name:\s*'([a-z_]+)'/)
    if (nameMatch === null) continue
    const props = new Map()
    for (const prop of line.matchAll(/key:\s*'([A-Za-z_]+)',\s*values:\s*\[([^\]]*)\]/g)) {
      props.set(prop[1], parseQuoted(prop[2], /'([^']*)'/g))
    }
    events.set(nameMatch[1], props)
  }
  return events
}

/**
 * 解析安卓 `TelemetryEventCatalog.kt`。
 * 认的写法：`TelemetryEventSpec("x", listOf(TelemetryPropSpec("k", listOf("a", "b"))))`，无 props 写 `emptyList()`。
 *
 * @param {string} text
 * @returns {Map<string, Map<string, string[]>>}
 */
export function parseAndroidTelemetry(text) {
  const events = new Map()
  const eventPattern = /TelemetryEventSpec\("([a-z_]+)",\s*([\s\S]*?)\)\s*,?\s*$/gm
  for (const match of text.matchAll(eventPattern)) {
    const props = new Map()
    for (const prop of match[2].matchAll(/TelemetryPropSpec\("([A-Za-z_]+)",\s*(?:listOf\(([^)]*)\)|emptyList\(\))\)/g)) {
      props.set(prop[1], parseQuoted(prop[2] ?? '', /"([^"]*)"/g))
    }
    events.set(match[1], props)
  }
  return events
}

/** 按给定正则抽取所有引号内容。 */
function parseQuoted(body, pattern) {
  const values = []
  for (const match of String(body).matchAll(pattern)) values.push(match[1])
  return values
}

/** 取 SQL 里某个函数定义体（从 `function <name>` 到下一个 `$$;`）。 */
function sqlFunctionBody(text, name) {
  const start = text.indexOf(`function public.${name}(`)
  if (start < 0) return null
  const end = text.indexOf('$$;', start)
  return end < 0 ? null : text.slice(start, end)
}

/**
 * 解析服务端白名单迁移。
 *
 * @param {string} text
 * @returns {Map<string, Map<string, string[]>>|null}
 */
export function parseServerTelemetry(text) {
  const known = sqlFunctionBody(text, 'telemetry_known_events')
  const allow = sqlFunctionBody(text, 'telemetry_event_props_allowlist')
  const values = sqlFunctionBody(text, 'telemetry_event_prop_values')
  if (known === null || allow === null) return null

  const names = parseSqlTextArray(known)
  const allowed = new Map()
  for (const match of allow.matchAll(/\(\s*'([a-z_]+)',\s*array\[([^\]]*)\]/g)) {
    allowed.set(match[1], new Set(parseSqlTextArray(match[2])))
  }
  const enumValues = new Map()
  if (values !== null) {
    for (const match of values.matchAll(/\(\s*'([a-z_]+)',\s*'([A-Za-z_]+)',\s*array\[([^\]]*)\]\s*\)/g)) {
      enumValues.set(`${match[1]}/${match[2]}`, parseSqlTextArray(match[3]))
    }
  }

  const events = new Map()
  for (const name of names) {
    const keys = allowed.get(name)
    if (keys === undefined) continue
    const props = new Map()
    for (const key of keys) props.set(key, enumValues.get(`${name}/${key}`) ?? [])
    events.set(name, props)
  }
  return events
}

/** 把 Map 的键集合排序后化成数组，便于逐一比对。 */
function sortedKeys(map) {
  return [...map.keys()].sort()
}

/**
 * 埋点事件契约三方比对（第 6 项校验）。
 *
 * 顺序即承诺：
 *   1. 先断言服务端白名单解析成功且非空——解析失效会让这条门禁退化成永远通过的 no-op；
 *   2. 再比事件名集合（三方向，多/少都点名）；
 *   3. 再比每个事件的 props 键集合（三方向）；
 *   4. 最后比枚举取值集合（鸿蒙 ↔ 安卓；服务端有枚举时也参与）。
 *
 * @param {Map<string, Map<string, string[]>>|null} server
 * @param {Map<string, Map<string, string[]>>} harmony
 * @param {Map<string, Map<string, string[]>>} android
 * @returns {string[]} findings
 */
export function checkTelemetryParity(server, harmony, android) {
  const findings = []
  if (server === null || server.size === 0) {
    return ['服务端白名单解析出 0 个事件（20261205000000_telemetry_events.sql 的结构变了？先修解析再谈一致）']
  }
  if (harmony.size === 0) findings.push('鸿蒙 TelemetryEventCatalog.ets 解析出 0 个事件（写法变了？）')
  if (android.size === 0) findings.push('安卓 TelemetryEventCatalog.kt 解析出 0 个事件（写法变了？）')

  const sides = [
    ['服务端 SQL', server],
    ['鸿蒙目录', harmony],
    ['安卓目录', android]
  ]

  // 事件名：以服务端为准点名缺失，再两两对称比（单方向遍历会漏「某端多一个」）
  for (const [label, map] of sides.slice(1)) {
    for (const name of sortedKeys(server)) {
      if (!map.has(name)) findings.push(`埋点事件「${name}」在服务端有、${label}缺`)
    }
  }
  for (const name of sortedKeys(harmony)) {
    if (!server.has(name)) findings.push(`埋点事件「${name}」只在鸿蒙目录有，服务端白名单不收`)
    if (!android.has(name)) findings.push(`埋点事件「${name}」只在鸿蒙目录有，安卓目录缺`)
  }
  for (const name of sortedKeys(android)) {
    if (!server.has(name)) findings.push(`埋点事件「${name}」只在安卓目录有，服务端白名单不收`)
    if (!harmony.has(name)) findings.push(`埋点事件「${name}」只在安卓目录有，鸿蒙目录缺`)
  }

  // props 键与取值：只比三方都认识的事件
  for (const name of sortedKeys(harmony)) {
    if (!android.has(name) || !server.has(name)) continue
    const h = harmony.get(name)
    const a = android.get(name)
    const s = server.get(name)

    for (const key of sortedKeys(h)) {
      if (!a.has(key)) findings.push(`埋点「${name}」的 props 键「${key}」只在鸿蒙侧，安卓缺`)
      if (!s.has(key)) findings.push(`埋点「${name}」的 props 键「${key}」只在鸿蒙侧，服务端白名单不收`)
    }
    for (const key of sortedKeys(a)) {
      if (!h.has(key)) findings.push(`埋点「${name}」的 props 键「${key}」只在安卓侧，鸿蒙缺`)
      if (!s.has(key)) findings.push(`埋点「${name}」的 props 键「${key}」只在安卓侧，服务端白名单不收`)
    }
    for (const key of sortedKeys(s)) {
      if (s.get(key).length === 0) continue // 数值型键（如 exercise_count）无枚举，不比取值
      if (!h.has(key)) findings.push(`埋点「${name}」的 props 键「${key}」只在服务端白名单，双端都缺`)
    }

    for (const key of sortedKeys(h)) {
      if (!a.has(key)) continue
      const hv = h.get(key)
      const av = a.get(key)
      if (hv.length === 0 && av.length === 0) continue
      const missingInAndroid = hv.filter((value) => !av.includes(value))
      const missingInHarmony = av.filter((value) => !hv.includes(value))
      if (missingInAndroid.length > 0) {
        findings.push(`埋点「${name}.${key}」取值只在鸿蒙侧：${missingInAndroid.join(', ')}`)
      }
      if (missingInHarmony.length > 0) {
        findings.push(`埋点「${name}.${key}」取值只在安卓侧：${missingInHarmony.join(', ')}`)
      }
      const sv = s.get(key) ?? []
      if (sv.length > 0) {
        const notInServer = hv.filter((value) => !sv.includes(value))
        if (notInServer.length > 0) {
          findings.push(`埋点「${name}.${key}」取值不在服务端白名单：${notInServer.join(', ')}`)
        }
      }
    }
  }

  return findings
}

/**
 * 解析登录渠道映射表，取出 `渠道标识 → 枚举值` 的键值对。
 *
 * 两端写法不同（鸿蒙 `['a', 'b']` 二维数组 / 安卓 `"a" to "b"`），所以用同一条正则抓成对：
 * 只认「一对相邻的引号字符串」，忽略表头与注释；任一文件解析出 0 对即由调用方判红。
 *
 * @param {string} text 源码全文
 * @returns {Array<[string, string]>} 键值对（保持书写顺序）
 */
export function parseLoginMethodTable(text) {
  const pairs = []
  const source = String(text)
  const arrayLike = /\[\s*'([a-z0-9_]+)'\s*,\s*'([a-z0-9_]+)'\s*\]/g
  const kotlinLike = /"([a-z0-9_]+)"\s*to\s*"([a-z0-9_]+)"/g
  let match = arrayLike.exec(source)
  while (match !== null) {
    pairs.push([match[1], match[2]])
    match = arrayLike.exec(source)
  }
  if (pairs.length === 0) {
    match = kotlinLike.exec(source)
    while (match !== null) {
      pairs.push([match[1], match[2]])
      match = kotlinLike.exec(source)
    }
  }
  return pairs
}

/**
 * 登录渠道映射表双端同值（第 10 项校验）。
 *
 * 顺序不比（映射表语义是集合），但**双向**比：任何一侧多一对、少一对、值不同都点名。
 * 为什么值也要比：渠道映射错到错的枚举值时，服务端会用 `props_value_not_allowed` 拒掉整行，
 * 而客户端 `isAllowed()` 只看「值在枚举里」——两端都写错成同一个错值才会一起绿，所以
 * 这一项只保证「两端一致」，枚举合法性由第 6/8 项对 contracts 保证。
 *
 * @param {Array<[string, string]>} harmonyPairs
 * @param {Array<[string, string]>} androidPairs
 * @returns {string[]} findings
 */
export function checkLoginMethodParity(harmonyPairs, androidPairs) {
  const findings = []
  if (harmonyPairs.length === 0) {
    findings.push('鸿蒙 LoginMethodTelemetry.ets 解析出 0 条渠道映射（写法变了？）')
  }
  if (androidPairs.length === 0) {
    findings.push('安卓 LoginMethodTelemetry.kt 解析出 0 条渠道映射（写法变了？）')
  }
  if (findings.length > 0) return findings

  const harmonyMap = new Map(harmonyPairs)
  const androidMap = new Map(androidPairs)
  for (const [key, value] of harmonyMap) {
    if (!androidMap.has(key)) {
      findings.push(`登录渠道「${key}」只在鸿蒙映射表里，安卓缺`)
    } else if (androidMap.get(key) !== value) {
      findings.push(`登录渠道「${key}」两端映射不一致：鸿蒙「${value}」 vs 安卓「${androidMap.get(key)}」`)
    }
  }
  for (const key of androidMap.keys()) {
    if (!harmonyMap.has(key)) findings.push(`登录渠道「${key}」只在安卓映射表里，鸿蒙缺`)
  }
  return findings
}

/**
 * 从隐私政策里取出「使用行为统计」事件表的**事件名集合**。
 *
 * 只认形如 `| login_success | 登录成功 |` 的表格行首列（全小写 + 下划线）。不按标题定位、
 * 不按章节号切：政策文本随时会被法务改措辞，靠 `七、` 这种章节号去切会在改版时静默失效。
 *
 * @param {string} text 政策全文
 * @returns {Set<string>} 事件名（解析不到即空集，由调用方当作红报）
 */
export function parsePolicyEventNames(text) {
  const names = new Set()
  for (const line of String(text).split(/\r?\n/)) {
    const trimmed = line.trim()
    if (!trimmed.startsWith('|')) continue
    const cells = trimmed.split('|').map((cell) => cell.trim())
    // cells[0] 是行首竖线左侧的空串
    // 主真源 md 里事件名包在反引号里（`| \`login_success\` | …|`），先剥掉再判。
    const first = (cells.length > 2 ? cells[1] : '').replace(/[`*]/g, '').trim()
    if (/^[a-z][a-z0-9]*(_[a-z0-9]+)+$/.test(first)) names.add(first)
  }
  return names
}

/**
 * 隐私政策 ↔ 埋点契约一致性（第 9 项校验）。
 *
 * 双向比对：政策列了却没实现 = 对用户承诺了不存在的采集；实现了却没列 = 上线即与签认文本冲突。
 * 任何一个政策文件解析出 0 个事件名都判红——解析失效不能退化成「都对得上」。
 *
 * @param {Map<string, Map<string, string[]>>|null} contract
 * @param {Array<{label: string, names: Set<string>}>} policies
 * @returns {string[]} findings
 */
export function checkPolicyTelemetryParity(contract, policies) {
  if (contract === null || contract.size === 0) {
    return ['contracts/telemetry-events.json 解析出 0 个事件，无法与隐私政策比对']
  }
  const findings = []
  for (const policy of policies) {
    if (policy.names.size === 0) {
      findings.push(`${policy.label} 解析出 0 个埋点事件名（政策里的事件表被改了写法？先修解析再谈一致）`)
      continue
    }
    for (const name of sortedKeys(contract)) {
      if (!policy.names.has(name)) {
        findings.push(`埋点事件「${name}」在契约里，但${policy.label}未向用户披露（上线即违规）`)
      }
    }
    for (const name of policy.names) {
      if (!contract.has(name)) {
        findings.push(`${policy.label} 向用户披露了埋点事件「${name}」，但契约与两端都没有这个事件`)
      }
    }
  }
  return findings
}

/**
 * 解析跨端埋点契约 `contracts/telemetry-events.json`。
 *
 * 形状归一成与服务端解析一致的 `Map<事件名, Map<prop 键, 枚举数组>>`：契约里 `type: integer`
 * 的键没有 `values`，归一成空数组（与服务端「无数值白名单」同义，表示按类型/区间校验）。
 *
 * @param {string} text JSON 全文
 * @returns {Map<string, Map<string, string[]>>|null} 结构不对返回 null（由调用方当作红报）
 */
export function parseContractTelemetry(text) {
  if (typeof text !== 'string' || text.trim().length === 0) return null
  let doc
  try {
    doc = JSON.parse(text)
  } catch {
    return null
  }
  if (doc === null || typeof doc !== 'object' || !Array.isArray(doc.events)) return null
  const events = new Map()
  for (const event of doc.events) {
    if (event === null || typeof event !== 'object') return null
    if (typeof event.name !== 'string' || event.name.length === 0) return null
    const props = new Map()
    const declared = Array.isArray(event.props) ? event.props : []
    for (const prop of declared) {
      if (prop === null || typeof prop !== 'object') return null
      if (typeof prop.key !== 'string' || prop.key.length === 0) return null
      props.set(prop.key, Array.isArray(prop.values) ? prop.values.map((value) => String(value)) : [])
    }
    events.set(event.name, props)
  }
  return events
}

/**
 * 埋点契约单一真源比对（第 8 项校验）。
 *
 * 顺序即承诺：
 *   1. 先断言契约解析成功且非空——解析失效会让这条门禁退化成永远通过的 no-op；
 *   2. 再逐个载体（服务端 / 鸿蒙 / 安卓）与契约**双向**比事件名集合（多一个、少一个都点名）；
 *   3. 再比每个事件的 props 键集合（双向）；
 *   4. 最后比枚举取值集合（一侧无数值（数值型键）时跳过，不是「不一致」）。
 *
 * @param {Map<string, Map<string, string[]>>|null} contract
 * @param {Map<string, Map<string, string[]>>|null} server
 * @param {Map<string, Map<string, string[]>>} harmony
 * @param {Map<string, Map<string, string[]>>} android
 * @returns {string[]} findings
 */
export function checkTelemetryContractParity(contract, server, harmony, android) {
  if (contract === null || contract.size === 0) {
    return ['contracts/telemetry-events.json 解析出 0 个事件（结构变了？跑 node tools/export-telemetry-catalog.mjs 重新生成）']
  }
  const findings = []
  const sides = [
    ['服务端 SQL', server],
    ['鸿蒙目录', harmony],
    ['安卓目录', android]
  ]
  for (const [label, map] of sides) {
    if (map === null || map === undefined) {
      findings.push(`${label}解析失败，无法与 contracts/telemetry-events.json 比对`)
      continue
    }
    for (const name of sortedKeys(contract)) {
      if (!map.has(name)) findings.push(`契约登记了埋点事件「${name}」，${label}缺`)
    }
    for (const name of sortedKeys(map)) {
      if (!contract.has(name)) findings.push(`埋点事件「${name}」只在${label}有，contracts/telemetry-events.json 未登记`)
    }
    for (const name of sortedKeys(contract)) {
      if (!map.has(name)) continue
      const expected = contract.get(name)
      const actual = map.get(name)
      for (const key of sortedKeys(expected)) {
        if (!actual.has(key)) findings.push(`契约「${name}」声明了 props 键「${key}」，${label}缺`)
      }
      for (const key of sortedKeys(actual)) {
        if (!expected.has(key)) findings.push(`埋点「${name}」的 props 键「${key}」只在${label}有，契约未登记`)
      }
      for (const key of sortedKeys(expected)) {
        if (!actual.has(key)) continue
        const declared = expected.get(key)
        const implemented = actual.get(key)
        if (declared.length === 0 || implemented.length === 0) continue
        for (const value of declared) {
          if (!implemented.includes(value)) findings.push(`契约「${name}.${key}」取值「${value}」${label}缺`)
        }
        for (const value of implemented) {
          if (!declared.includes(value)) findings.push(`埋点「${name}.${key}」取值「${value}」只在${label}有，契约未登记`)
        }
      }
    }
  }
  return findings
}

/**
 * 取行内第一个反引号包裹的片段；无则返回原文。
 * 表格里的路径常带中文括注（如 `app\PencilAppShell`（应用壳，非内容页）），
 * 单纯去首尾反引号取不到值。
 */
function extractCode(text) {
  const match = String(text).match(/`([^`]+)`/)
  return match === null ? String(text).trim() : match[1].trim()
}

/** 把 `features\pencil\pages\PencilHomePage` 归一成 `features/pencil/pages/PencilHomePage`。 */
function normalizePath(text) {
  return extractCode(text).replace(/\\/g, '/').replace(/\.ets$/, '')
}

/**
 * 解析对等清单与豁免表。
 *
 * 文档里共有三张表，靠表头关键词区分：
 *   - 对等清单：表头含「鸿蒙页」（4 列：序号 / 鸿蒙页 / 安卓屏 / 对等）
 *   - 已知不对称（豁免）：表头含「复核方式」（5 列：序号 / 项 / 不对称内容 / 理由 / 复核方式）
 *   - 待裁决项：表头含「问题」（跳过，不是约束）
 *
 * @param {string} text
 * @returns {{parity: Array<{harmony: string, android: string, line: number}>, exemptions: Array<{item: string, reason: string, verify: string, line: number}>}}
 */
export function parseParityDoc(text) {
  const lines = text.split(/\r?\n/)
  const parity = []
  const exemptions = []
  let mode = null

  for (let i = 0; i < lines.length; i += 1) {
    const raw = lines[i].trim()
    if (!raw.startsWith('|')) {
      if (raw === '' || raw.startsWith('#')) mode = null
      continue
    }
    const cells = splitRow(raw)

    if (cells.includes('鸿蒙页')) {
      mode = 'parity'
      continue
    }
    if (cells.includes('复核方式')) {
      mode = 'exempt'
      continue
    }
    if (cells.includes('问题')) {
      mode = 'pending'
      continue
    }
    if (cells.every((cell) => /^[-:]+$/.test(cell))) continue // 分隔行

    if (mode === 'parity' && cells.length === 4) {
      parity.push({
        harmony: normalizePath(cells[1]),
        android: extractCode(cells[2]),
        line: i + 1
      })
    } else if (mode === 'exempt' && cells.length === 5) {
      exemptions.push({
        item: clean(cells[1]),
        content: clean(cells[2]),
        reason: clean(cells[3]),
        verify: clean(cells[4]),
        line: i + 1
      })
    }
  }

  if (parity.length === 0) fail('对等清单解析出 0 行；表头必须含「鸿蒙页」且 4 列')
  if (exemptions.length === 0) fail('豁免表解析出 0 行；表头必须含「复核方式」且 5 列')
  return { parity, exemptions }
}

/** 从安卓 gradle 读 applicationId。 */
export function parseApplicationId(gradleText) {
  const match = gradleText.match(/applicationId\s*=\s*"([^"]+)"/)
  return match === null ? null : match[1]
}

/** 从鸿蒙 app.json5 读 bundleName。 */
export function parseBundleName(appJson5Text) {
  const match = appJson5Text.match(/"bundleName"\s*:\s*"([^"]+)"/)
  return match === null ? null : match[1]
}

/**
 * 核心校验。
 *
 * @param {{parity: Array, exemptions: Array}} parsed 解析结果
 * @param {{pages: string[], screenDirs: string[], applicationId: string|null, bundleName: string|null}} facts 磁盘事实
 * @returns {string[]} findings
 */
export function checkParity(parsed, facts) {
  const findings = []
  const harmonyListed = new Set(parsed.parity.map((row) => row.harmony))

  // 1. 每个注册页都要在清单里（豁免行用 `—` 开头表示「无对应」，不算覆盖）
  for (const page of facts.pages) {
    const normalized = normalizePath(page)
    if (!harmonyListed.has(normalized)) {
      findings.push(`鸿蒙注册页未登记对等关系：${normalized}（加到 dual-platform-parity.md 的对等清单，或说明为单端独有）`)
    }
  }

  // 2. 每个安卓屏目录都要在清单里出现，或在豁免表里
  const androidDirs = new Set()
  for (const row of parsed.parity) {
    const dir = row.android.split(/[\\/]/)[0].trim()
    if (dir !== '' && dir !== '—' && dir !== '**（无对应）**') androidDirs.add(dir)
  }
  const exemptText = parsed.exemptions.map((row) => `${row.item} ${row.reason}`).join(' ')

  for (const dir of facts.screenDirs) {
    if (androidDirs.has(dir)) continue
    if (exemptText.includes(dir)) continue
    findings.push(`安卓屏目录未登记：${dir}（加到对等清单，或在已知不对称表里给理由）`)
  }

  // 3. 上架身份必须双端一致
  if (facts.applicationId === null) {
    findings.push('无法从 apps/android/app/build.gradle.kts 读到 applicationId')
  } else if (facts.bundleName === null) {
    findings.push('无法从 apps/harmony/AppScope/app.json5 读到 bundleName')
  } else if (facts.applicationId !== facts.bundleName) {
    findings.push(`上架身份不一致：安卓 applicationId「${facts.applicationId}」≠ 鸿蒙 bundleName「${facts.bundleName}」`)
  }

  // 4. 豁免必须写清理由与复核方式
  for (const row of parsed.exemptions) {
    if (row.reason === '' || row.reason === '—') {
      findings.push(`第 ${row.line} 行豁免「${row.item}」缺理由（空白豁免等于没写）`)
    }
    if (row.verify === '' || row.verify === '—') {
      findings.push(`第 ${row.line} 行豁免「${row.item}」缺复核方式`)
    }
  }

  return findings
}

// ── 首练卡固定动作集合（第 7 项） ──────────────────────────────
//
// 两端各写一份 exerciseId 列表（仓库没有共享代码层），必须逐项逐序一致；同时回查内容库种子，
// 因为「id 拼错」在两个端度上都是静默的：卡片会少一个动作，用户看到的只是 3 个而不是 4 个。
// 名字可以改（名称由内容库提供），**id 不能改**。

/**
 * 从一端源码里取出固定动作 id 列表（保持书写顺序）。
 *
 * @param {string} text 源码全文
 * @param {string} marker 声明名（鸿蒙 `FIRST_WORKOUT_EXERCISE_IDS` / 安卓 `EXERCISE_IDS`）
 * @returns {string[]} 未解析到时返回空数组（由调用方当作红报）
 */
export function parseFirstWorkoutIds(text, marker) {
  if (typeof text !== 'string' || text.length === 0) return []
  let from = 0
  while (true) {
    const at = text.indexOf(marker, from)
    if (at < 0) return []
    from = at + marker.length
    // 从声明名往后找第一个「赋值」后的数组/ listOf 容器
    const eq = text.indexOf('=', from)
    if (eq < 0 || eq - from > 200) continue
    const openBracket = text.indexOf('[', eq)
    const openListOf = text.indexOf('listOf(', eq)
    let start = -1
    let close = ']'
    if (openListOf >= 0 && (openBracket < 0 || openListOf < openBracket)) {
      start = openListOf + 'listOf('.length
      close = ')'
    } else if (openBracket >= 0) {
      start = openBracket + 1
    }
    if (start < 0) continue
    const end = text.indexOf(close, start)
    if (end < 0) continue
    const body = text.slice(start, end)
    const ids = []
    const quoted = body.match(/['"]([A-Za-z0-9_]+)['"]/g)
    if (quoted === null) continue
    for (const token of quoted) ids.push(token.slice(1, -1))
    if (ids.length > 0) return ids
  }
}

/**
 * 首练卡固定动作集合比对（第 7 项校验）。
 *
 * 顺序即承诺：
 *   1. 先断言两端都能解析出非空列表——解析失效会让这条门禁退化成永远通过的 no-op；
 *   2. 再比长度与逐项取值（顺序也是契约：它是卡片与训练页的动作顺序）；
 *   3. 最后回查内容库种子——两端写得一样但都拼错时，前两步是绿的。
 *
 * @param {string[]} harmonyIds
 * @param {string[]} androidIds
 * @param {Set<string>|null} contentIds 内容库种子里的 exerciseId（null = 种子读不到）
 * @returns {string[]} findings
 */
export function checkFirstWorkoutIdsParity(harmonyIds, androidIds, contentIds) {
  const findings = []
  if (harmonyIds.length === 0) {
    findings.push('鸿蒙 FirstWorkoutPlanService.ets 解析出 0 个首练卡动作 id（声明写法变了？）')
  }
  if (androidIds.length === 0) {
    findings.push('安卓 FirstWorkoutPlanService.kt 解析出 0 个首练卡动作 id（声明写法变了？）')
  }
  if (findings.length > 0) return findings

  if (harmonyIds.length !== androidIds.length) {
    findings.push(
      `首练卡动作数量不一致：鸿蒙 ${harmonyIds.length} 个、安卓 ${androidIds.length} 个`
    )
  }
  const shared = Math.min(harmonyIds.length, androidIds.length)
  for (let index = 0; index < shared; index += 1) {
    if (harmonyIds[index] !== androidIds[index]) {
      findings.push(
        `首练卡第 ${index + 1} 个动作 id 不一致：鸿蒙「${harmonyIds[index]}」 vs 安卓「${androidIds[index]}」`
      )
    }
  }

  if (contentIds === null || contentIds.size === 0) {
    findings.push('内容库种子解析出 0 个 exerciseId（exercises.zh-CN.jsonl 读不到或结构变了）')
    return findings
  }
  for (const id of harmonyIds) {
    if (!contentIds.has(id)) {
      findings.push(`首练卡动作 id「${id}」不在内容库种子里（拼错？会被静默剔除，卡片少一个动作）`)
    }
  }
  return findings
}

/**
 * 从内容库种子 JSONL 读出全部 exerciseId。
 *
 * @param {string} text
 * @returns {Set<string>}
 */
export function parseContentSeedIds(text) {
  const ids = new Set()
  for (const line of String(text).split('\n')) {
    const trimmed = line.trim()
    if (trimmed.length === 0) continue
    const match = trimmed.match(/"exerciseId"\s*:\s*"([^"]+)"/)
    if (match !== null) ids.add(match[1])
  }
  return ids
}

function readOrNull(absPath) {
  return existsSync(absPath) ? readFileSync(absPath, 'utf8') : null
}

function main() {
  if (!existsSync(PARITY_DOC)) fail(`对等文档不存在：${PARITY_DOC}`)

  const parsed = parseParityDoc(readFileSync(PARITY_DOC, 'utf8'))

  const mainPagesText = readOrNull(MAIN_PAGES)
  if (mainPagesText === null) fail(`页面注册表不存在：${MAIN_PAGES}`)
  const profile = JSON.parse(mainPagesText)
  if (!Array.isArray(profile.src)) fail('main_pages.json 的 src 必须是数组')

  if (!existsSync(ANDROID_SCREENS)) fail(`安卓 screens 目录不存在：${ANDROID_SCREENS}`)
  const screenDirs = readdirSync(ANDROID_SCREENS).filter((name) =>
    statSync(resolve(ANDROID_SCREENS, name)).isDirectory()
  )

  const gradleText = readOrNull(ANDROID_GRADLE)
  const appText = readOrNull(HARMONY_APP)

  const findings = checkParity(parsed, {
    pages: profile.src,
    screenDirs,
    applicationId: gradleText === null ? null : parseApplicationId(gradleText),
    bundleName: appText === null ? null : parseBundleName(appText)
  })

  // 5. 头像色键配色：两端 15 个字面色值逐键逐值比（源码文件缺失即红，不退化成跳过）
  const harmonyTintText = readOrNull(HARMONY_AVATAR_TINT)
  if (harmonyTintText === null) fail(`鸿蒙头像配色文件不存在：${HARMONY_AVATAR_TINT}`)
  const androidProfileText = readOrNull(ANDROID_PROFILE_SCREEN)
  if (androidProfileText === null) fail(`安卓 ProfileScreen 文件不存在：${ANDROID_PROFILE_SCREEN}`)
  findings.push(
    ...checkAvatarTintParity(
      parseHarmonyAvatarTints(harmonyTintText),
      parseAndroidAvatarTints(androidProfileText)
    )
  )

  // 6. 埋点事件契约：服务端白名单 ↔ 鸿蒙目录 ↔ 安卓目录，事件名 / props 键 / 枚举值三方一致
  const telemetrySql = readOrNull(TELEMETRY_SQL)
  if (telemetrySql === null) fail(`埋点白名单迁移不存在：${TELEMETRY_SQL}`)
  const harmonyTelemetryText = readOrNull(HARMONY_TELEMETRY)
  if (harmonyTelemetryText === null) fail(`鸿蒙埋点事件目录不存在：${HARMONY_TELEMETRY}`)
  const androidTelemetryText = readOrNull(ANDROID_TELEMETRY)
  if (androidTelemetryText === null) fail(`安卓埋点事件目录不存在：${ANDROID_TELEMETRY}`)

  const harmonyTelemetry = parseHarmonyTelemetry(harmonyTelemetryText)
  const androidTelemetry = parseAndroidTelemetry(androidTelemetryText)
  const serverTelemetry = parseServerTelemetry(telemetrySql)
  findings.push(...checkTelemetryParity(serverTelemetry, harmonyTelemetry, androidTelemetry))

  // 7. 首练卡固定动作集合：两端 id 列表逐项逐序一致，且每个 id 在内容库种子里真实存在
  const harmonyFirstWorkoutText = readOrNull(HARMONY_FIRST_WORKOUT)
  if (harmonyFirstWorkoutText === null) fail(`鸿蒙首练卡服务不存在：${HARMONY_FIRST_WORKOUT}`)
  const androidFirstWorkoutText = readOrNull(ANDROID_FIRST_WORKOUT)
  if (androidFirstWorkoutText === null) fail(`安卓首练卡服务不存在：${ANDROID_FIRST_WORKOUT}`)
  const contentSeedText = readOrNull(CONTENT_SEED_EXERCISES)
  if (contentSeedText === null) fail(`内容库种子不存在：${CONTENT_SEED_EXERCISES}`)

  const harmonyFirstWorkoutIds = parseFirstWorkoutIds(harmonyFirstWorkoutText, 'FIRST_WORKOUT_EXERCISE_IDS')
  const androidFirstWorkoutIds = parseFirstWorkoutIds(androidFirstWorkoutText, 'EXERCISE_IDS')
  const contentSeedIds = parseContentSeedIds(contentSeedText)
  findings.push(
    ...checkFirstWorkoutIdsParity(harmonyFirstWorkoutIds, androidFirstWorkoutIds, contentSeedIds)
  )

  // 8. 埋点契约单一真源：contracts/telemetry-events.json ↔ 服务端白名单 ↔ 两端 catalog
  const contractText = readOrNull(TELEMETRY_CONTRACT)
  if (contractText === null) fail(`埋点契约生成物不存在：${TELEMETRY_CONTRACT}（跑 node tools/export-telemetry-catalog.mjs）`)
  const contractTelemetry = parseContractTelemetry(contractText)
  findings.push(
    ...checkTelemetryContractParity(contractTelemetry, serverTelemetry, harmonyTelemetry, androidTelemetry)
  )

  // 9. 隐私政策 ↔ 埋点契约：政策事件表必须与契约同集（列了没实现 / 实现了没列都判红）
  const policyStates = []
  for (const [label, policyPath] of POLICY_FILES) {
    const policyText = readOrNull(policyPath)
    if (policyText === null) fail(`隐私政策文件不存在：${policyPath}`)
    policyStates.push({ label: label, names: parsePolicyEventNames(policyText) })
  }
  findings.push(...checkPolicyTelemetryParity(contractTelemetry, policyStates))

  // 10. 登录渠道 → 埋点 method 枚举值：两端映射表同值（否则一端上报成功、一端被 400）
  const harmonyLoginMethodText = readOrNull(HARMONY_LOGIN_METHOD)
  if (harmonyLoginMethodText === null) fail(`鸿蒙登录渠道映射表不存在：${HARMONY_LOGIN_METHOD}`)
  const androidLoginMethodText = readOrNull(ANDROID_LOGIN_METHOD)
  if (androidLoginMethodText === null) fail(`安卓登录渠道映射表不存在：${ANDROID_LOGIN_METHOD}`)
  const harmonyLoginPairs = parseLoginMethodTable(harmonyLoginMethodText)
  const androidLoginPairs = parseLoginMethodTable(androidLoginMethodText)
  findings.push(...checkLoginMethodParity(harmonyLoginPairs, androidLoginPairs))

  // 检查项总数：各类被逐项比对的条目数之和（用来让「跑了多少」可核，而不是只看有没有红）。
  const checkedItems =
    parsed.parity.length +
    parsed.exemptions.length +
    screenDirs.length +
    (serverTelemetry === null ? 0 : serverTelemetry.size) +
    (contractTelemetry === null ? 0 : contractTelemetry.size) +
    policyStates.length +
    harmonyLoginPairs.length +
    harmonyFirstWorkoutIds.length +
    5 /* 头像色 5 个具名键 */

  if (findings.length > 0) {
    console.error(`[dual-platform] ${findings.length} 处不一致：`)
    for (const finding of findings) console.error(`  - ${finding}`)
    emitCountLine('parity', Math.max(0, checkedItems - findings.length), findings.length)
    process.exit(1)
  }

  console.log(
    `[dual-platform] ${parsed.parity.length} 条对等关系、${parsed.exemptions.length} 条豁免、` +
      `${screenDirs.length} 个安卓屏目录、身份 ${profile.src.length}/${screenDirs.length} 双向覆盖一致、` +
      `头像色 5 具名键 ${EXPECTED_TINT_VALUES} 字面值一致（默认翡翠键走 token，本轮不覆盖）、` +
      `埋点事件 ${serverTelemetry.size} 个 · props 键 ${[...serverTelemetry.values()].reduce((n, p) => n + p.size, 0)} 个三方一致、` +
      `埋点契约 ${contractTelemetry === null ? 0 : contractTelemetry.size} 个事件与 contracts/telemetry-events.json 逐事件逐枚举值一致、` +
      `首练卡动作 id ${harmonyFirstWorkoutIds.length} 个两端同序且均在内容库种子里、` +
      `隐私政策 ${policyStates.length} 份事件表与契约同集、` +
      `登录渠道映射 ${harmonyLoginPairs.length} 条两端同值`
  )
  // 机器可读计数行：check-gates 用它判断「本门禁真的执行了」。
  // 零输出 / 无计数行的门禁一律判未执行（第六种假绿），不得当通过。
  emitCountLine('parity', checkedItems, 0)
}

// 仅在直接执行本文件时运行门禁；被 import（例如单测）时只暴露工具函数。
//
// 判据必须对**两侧都取 realpath**：只比字符串（`resolve(a) === resolve(b)`）时，经 C: 联结 /
// subst / 大小写不同路径调用会判 false → main() 不跑 → 零字节输出 + exit 0（假绿）。
// 见 tools/gate-cli.mjs 顶部说明。
const isDirectRun = isDirectInvocation(import.meta.url)

if (isDirectRun) {
  try {
    main()
  } catch (error) {
    // 任何异常都必须非零退出，并且**不留空输出**：调用方据此判红。
    console.error(error instanceof Error ? error.message : String(error))
    emitCountLine('parity', 0, 1)
    process.exit(1)
  }
}
