// check-parity.mjs 判据回归测试。
//
// 背景（红用例的来源）：双端对等长期只靠人记。本测试把四类漂移逐一点成红：
// 注册页漏登记、安卓屏目录漏登记、上架身份不一致、豁免缺理由/缺复核方式。
// 另有两个已踩过的解析坑：`\|` 转义把表格行切碎、路径带中文括注取不到值。
//
// 运行：node --test tools/check-parity.test.mjs（cwd = apps/harmony）

import { test } from 'node:test'
import assert from 'node:assert/strict'

import {
  parseParityDoc,
  parseApplicationId,
  parseBundleName,
  checkParity,
  parseHarmonyTelemetry,
  parseAndroidTelemetry,
  parseServerTelemetry,
  checkTelemetryParity,
  parseFirstWorkoutIds,
  parseContentSeedIds,
  checkFirstWorkoutIdsParity
} from './check-parity.mjs'

/** 造一份最小对等文档：parity 4 列、豁免 5 列。 */
function makeDoc(parityRows, exemptionRows) {
  const parityHead = [
    '## 对等清单',
    '',
    '| # | 鸿蒙页 | 安卓 Screen | 对等 |',
    '|---|---|---|---|'
  ]
  const parityBody = parityRows.map((row, i) =>
    `| ${i + 1} | \`${row.harmony}\` | \`${row.android}\` | ✅ |`
  )
  const exemptHead = [
    '',
    '## 已知不对称',
    '',
    '| # | 项 | 不对称内容 | 理由 | 复核方式 |',
    '|---|---|---|---|---|'
  ]
  const exemptBody = exemptionRows.map((row, i) =>
    `| ${i + 1} | ${row.item} | ${row.content ?? '示意'} | ${row.reason} | ${row.verify} |`
  )
  return [...parityHead, ...parityBody, ...exemptHead, ...exemptBody].join('\n')
}

const BASE_PARITY = [{ harmony: 'features\\pencil\\pages\\PencilHomePage', android: 'home\\HomeScreen' }]
const BASE_EXEMPT = [{ item: '应用壳', reason: '框架差异', verify: '人工核对' }]

test('parseParityDoc：区分对等清单与豁免表，跳过待裁决表', function () {
  const text = [
    makeDoc(BASE_PARITY, BASE_EXEMPT),
    '',
    '## 待裁决项',
    '',
    '| # | 问题 | 为什么现在不能定 | 裁决方式 |',
    '|---|---|---|---|',
    '| 1 | 某问题 | 待测 | 读代码 |'
  ].join('\n')

  const { parity, exemptions } = parseParityDoc(text)

  assert.equal(parity.length, 1)
  assert.equal(parity[0].harmony, 'features/pencil/pages/PencilHomePage', '反斜杠应归一为正斜杠')
  assert.equal(parity[0].android, 'home\\HomeScreen')
  assert.equal(exemptions.length, 1, '待裁决表不应混入豁免')
})

test('parseParityDoc：表内 `\\|` 转义不切碎整行（实测漏过一条豁免）', function () {
  const text = makeDoc(BASE_PARITY, [
    ...BASE_EXEMPT,
    {
      item: '训练偏好',
      content: "grep '训练偏好\\|TrainingPreference' 零命中",
      reason: '鸿蒙侧未实现',
      verify: '补齐后移除'
    }
  ])

  const { exemptions } = parseParityDoc(text)

  assert.equal(exemptions.length, 2, '带 \\| 的行必须仍被解析，不能静默丢弃')
  assert.match(exemptions[1].content ?? '', /训练偏好\|TrainingPreference/)
})

test('parseParityDoc：路径带中文括注时取行内代码片段', function () {
  const text = [
    '| # | 鸿蒙页 | 安卓 Screen | 对等 |',
    '|---|---|---|---|',
    '| 19 | `app\\PencilAppShell`（应用壳，非内容页） | `FtApp.kt`（根） | ⚠️ |',
    '',
    '| # | 项 | 不对称内容 | 理由 | 复核方式 |',
    '|---|---|---|---|---|',
    '| 1 | 壳 | 示意 | 框架差异 | 人工核对 |'
  ].join('\n')

  const { parity } = parseParityDoc(text)

  assert.equal(parity[0].harmony, 'app/PencilAppShell', '必须剥掉括注只取反引号内容')
})

test('parseApplicationId / parseBundleName：从真实格式里取值', function () {
  const gradle = 'defaultConfig {\n    applicationId = "com.earthrhythm.fittracker"\n    minSdk = 24\n}'
  const app = '{\n  "app": {\n    "bundleName": "com.earthrhythm.fittracker"\n  }\n}'

  assert.equal(parseApplicationId(gradle), 'com.earthrhythm.fittracker')
  assert.equal(parseBundleName(app), 'com.earthrhythm.fittracker')
  assert.equal(parseApplicationId('没有这行'), null)
})

function facts(overrides = {}) {
  return {
    pages: ['features/pencil/pages/PencilHomePage'],
    screenDirs: ['home'],
    applicationId: 'com.earthrhythm.fittracker',
    bundleName: 'com.earthrhythm.fittracker',
    ...overrides
  }
}

test('checkParity：完整 fixture 全绿', function () {
  const parsed = parseParityDoc(makeDoc(BASE_PARITY, BASE_EXEMPT))
  const findings = checkParity(parsed, facts())
  assert.deepEqual(findings, [], `应无 finding，实际：${findings.join(' / ')}`)
})

test('checkParity：鸿蒙注册页漏登记对等关系 → 红', function () {
  const parsed = parseParityDoc(makeDoc(BASE_PARITY, BASE_EXEMPT))
  const findings = checkParity(parsed, facts({ pages: [...facts().pages, 'features/body/pages/BodyDataPage'] }))

  assert.equal(findings.length, 1)
  assert.match(findings[0], /未登记对等关系/)
  assert.match(findings[0], /BodyDataPage/)
})

test('checkParity：安卓屏目录漏登记 → 红', function () {
  const parsed = parseParityDoc(makeDoc(BASE_PARITY, BASE_EXEMPT))
  const findings = checkParity(parsed, facts({ screenDirs: ['home', 'settings'] }))

  assert.equal(findings.length, 1)
  assert.match(findings[0], /安卓屏目录未登记：settings/)
})

test('checkParity：豁免表提到该目录时视为已登记（绿）', function () {
  const parsed = parseParityDoc(
    makeDoc(BASE_PARITY, [{ item: 'preferences', reason: '鸿蒙侧未实现', verify: '补齐后移除' }])
  )
  const findings = checkParity(parsed, facts({ screenDirs: ['home', 'preferences'] }))

  assert.deepEqual(findings, [])
})

test('checkParity：上架身份不一致 → 红', function () {
  const parsed = parseParityDoc(makeDoc(BASE_PARITY, BASE_EXEMPT))
  const findings = checkParity(parsed, facts({ bundleName: 'com.example.other' }))

  assert.equal(findings.length, 1)
  assert.match(findings[0], /上架身份不一致/)
  assert.match(findings[0], /com\.example\.other/)
})

test('checkParity：豁免缺理由或复核方式 → 红', function () {
  const parsed = parseParityDoc(
    makeDoc(BASE_PARITY, [
      { item: '应用壳', reason: '—', verify: '人工核对' },
      { item: '训练预览', reason: '框架差异', verify: '—' }
    ])
  )
  const findings = checkParity(parsed, facts())

  assert.equal(findings.length, 2)
  assert.match(findings[0], /缺理由/)
  assert.match(findings[1], /缺复核方式/)
})

// ── 埋点事件契约（第 6 项） ─────────────────────────────────────────────────
// 红用例的来源：埋点最典型的失败不是崩溃，是「一端少发一个事件，三个月后才发现漏斗少一段」。

/** 鸿蒙目录 fixture：与 TelemetryEventCatalog.ets 同写法（一行一个事件）。 */
const HARMONY_TELEMETRY = [
  'export const TELEMETRY_EVENT_SPECS: TelemetryEventSpec[] = [',
  "  { name: 'login_success', props: [{ key: 'method', values: ['phone', 'email', 'wechat', 'qq', 'huawei'] }] },",
  "  { name: 'home_empty_state_shown', props: [] },",
  "  { name: 'plan_enabled', props: [{ key: 'source', values: ['preset', 'goal', 'first_workout'] }] },",
  "  { name: 'workout_completed', props: [{ key: 'exercise_count', values: [] }] },",
  ']'
].join('\n')

/** 安卓目录 fixture：与 TelemetryEventCatalog.kt 同写法。 */
const ANDROID_TELEMETRY = [
  'object TelemetryEventCatalog {',
  '    val EVENT_SPECS: List<TelemetryEventSpec> = listOf(',
  '        TelemetryEventSpec("login_success", listOf(TelemetryPropSpec("method", listOf("phone", "email", "wechat", "qq", "huawei")))),',
  '        TelemetryEventSpec("home_empty_state_shown", emptyList()),',
  '        TelemetryEventSpec("plan_enabled", listOf(TelemetryPropSpec("source", listOf("preset", "goal", "first_workout")))),',
  '        TelemetryEventSpec("workout_completed", listOf(TelemetryPropSpec("exercise_count", emptyList()))),',
  '    )',
  '}'
].join('\n')

/** 服务端白名单 fixture：与迁移里的三个函数同写法。 */
const SERVER_TELEMETRY = [
  'create or replace function public.telemetry_known_events()',
  'returns text[] language sql as $$',
  "  select array['login_success', 'home_empty_state_shown', 'plan_enabled', 'workout_completed'];",
  '$$;',
  'create or replace function public.telemetry_event_props_allowlist(p_event_name text)',
  'returns text[] language sql as $$',
  '  select a.keys from (values',
  "    ('login_success',           array['method']),",
  '    (\'home_empty_state_shown\',  array[]::text[]),',
  "    ('plan_enabled',            array['source']),",
  "    ('workout_completed',       array['exercise_count'])",
  '  ) as a(event_name, keys) where a.event_name = p_event_name;',
  '$$;',
  'create or replace function public.telemetry_event_prop_values(p_event_name text, p_key text)',
  'returns text[] language sql as $$',
  '  select v.values from (values',
  "    ('login_success',    'method', array['phone', 'email', 'wechat', 'qq', 'huawei']),",
  "    ('plan_enabled',     'source', array['preset', 'goal', 'first_workout'])",
  '  ) as v(event_name, key, values) where v.event_name = p_event_name and v.key = p_key;',
  '$$;'
].join('\n')

function threeWay(serverText = SERVER_TELEMETRY, harmonyText = HARMONY_TELEMETRY, androidText = ANDROID_TELEMETRY) {
  return checkTelemetryParity(
    parseServerTelemetry(serverText),
    parseHarmonyTelemetry(harmonyText),
    parseAndroidTelemetry(androidText)
  )
}

test('parseHarmonyTelemetry / parseAndroidTelemetry：真实写法解析出事件名、props 键与取值', function () {
  const harmony = parseHarmonyTelemetry(HARMONY_TELEMETRY)
  const android = parseAndroidTelemetry(ANDROID_TELEMETRY)

  assert.deepEqual([...harmony.keys()], ['login_success', 'home_empty_state_shown', 'plan_enabled', 'workout_completed'])
  assert.deepEqual([...android.keys()], [...harmony.keys()])
  assert.deepEqual(harmony.get('login_success').get('method'), ['phone', 'email', 'wechat', 'qq', 'huawei'])
  assert.deepEqual([...harmony.get('home_empty_state_shown').keys()], [], '无 props 事件必须解析成空键集')
  assert.deepEqual(android.get('workout_completed').get('exercise_count'), [], '数值型键无枚举')
})

test('parseServerTelemetry：从迁移的三个函数读出事件、键与枚举值', function () {
  const server = parseServerTelemetry(SERVER_TELEMETRY)

  assert.notEqual(server, null)
  assert.deepEqual([...server.keys()], ['login_success', 'home_empty_state_shown', 'plan_enabled', 'workout_completed'])
  assert.deepEqual([...server.get('login_success').keys()], ['method'])
  assert.deepEqual(server.get('plan_enabled').get('source'), ['preset', 'goal', 'first_workout'])
  assert.deepEqual([...server.get('home_empty_state_shown').keys()], [])
})

test('checkTelemetryParity：三方一致 → 绿', function () {
  const findings = threeWay()
  assert.deepEqual(findings, [], `应无 finding，实际：${findings.join(' / ')}`)
})

test('checkTelemetryParity：安卓端少一个事件 → 红（点出事件名）', function () {
  const android = ANDROID_TELEMETRY.replace(/.*TelemetryEventSpec\("plan_enabled".*\n/, '')
  const findings = threeWay(SERVER_TELEMETRY, HARMONY_TELEMETRY, android)

  assert.ok(findings.some((f) => /「plan_enabled」.*安卓目录缺/.test(f)), findings.join(' / '))
})

test('checkTelemetryParity：鸿蒙端事件名拼错 → 红（多一个 + 少一个都要点名）', function () {
  const harmony = HARMONY_TELEMETRY.replace("name: 'plan_enabled'", "name: 'plan_enabeld'")
  const findings = threeWay(SERVER_TELEMETRY, harmony, ANDROID_TELEMETRY)

  assert.ok(findings.some((f) => /「plan_enabeld」.*服务端白名单不收/.test(f)), findings.join(' / '))
  assert.ok(findings.some((f) => /「plan_enabled」.*鸿蒙目录缺/.test(f)), findings.join(' / '))
})

test('checkTelemetryParity：某端多一个 props 键 → 红', function () {
  const android = ANDROID_TELEMETRY.replace(
    'TelemetryPropSpec("method", listOf("phone", "email", "wechat", "qq", "huawei"))',
    'TelemetryPropSpec("method", listOf("phone", "email", "wechat", "qq", "huawei")), TelemetryPropSpec("planId", listOf("p1"))'
  )
  const findings = threeWay(SERVER_TELEMETRY, HARMONY_TELEMETRY, android)

  assert.ok(findings.some((f) => /props 键「planId」只在安卓侧/.test(f)), findings.join(' / '))
})

test('checkTelemetryParity：枚举取值漂移 → 红', function () {
  const android = ANDROID_TELEMETRY.replace('"qq", "huawei"', '"qq"')
  const findings = threeWay(SERVER_TELEMETRY, HARMONY_TELEMETRY, android)

  assert.ok(findings.some((f) => /login_success\.method」取值只在鸿蒙侧：huawei/.test(f)), findings.join(' / '))
})

test('checkTelemetryParity：服务端白名单解析不出事件 → 红（不允许退化成 no-op）', function () {
  const findings = threeWay('create or replace function public.telemetry_known_events() returns text[] as $$ select array[]; $$;')
  assert.equal(findings.length, 1)
  assert.match(findings[0], /服务端白名单解析出 0 个事件/)
})

// ── 首练卡固定动作集合（第 7 项） ──────────────────────────────────

const HARMONY_IDS_SRC = `export const FIRST_WORKOUT_EXERCISE_IDS: string[] = [
  'ex_push_up',
  'ex_bodyweight_glute_bridge',
  'ex_plank',
  'ex_mountain_climber'
]
export const FIRST_WORKOUT_MIN_ACTIONS: number = 3`

const ANDROID_IDS_SRC = `    val EXERCISE_IDS: List<String> = listOf(
        "ex_push_up",
        "ex_bodyweight_glute_bridge",
        "ex_plank",
        "ex_mountain_climber",
    )
    const val MIN_ACTIONS = 3`

const SEED = [
  '{"exerciseId":"ex_push_up","nameZh":"俯卧撑"}',
  '{"exerciseId":"ex_bodyweight_glute_bridge","nameZh":"臀桥"}',
  '{"exerciseId":"ex_plank","nameZh":"平板支撑"}',
  '{"exerciseId":"ex_mountain_climber","nameZh":"登山者"}'
].join('\n')

test('parseFirstWorkoutIds：两端各按自己的写法解析出同值同序列表', function () {
  assert.deepEqual(parseFirstWorkoutIds(HARMONY_IDS_SRC, 'FIRST_WORKOUT_EXERCISE_IDS'), [
    'ex_push_up',
    'ex_bodyweight_glute_bridge',
    'ex_plank',
    'ex_mountain_climber'
  ])
  assert.deepEqual(parseFirstWorkoutIds(ANDROID_IDS_SRC, 'EXERCISE_IDS'), [
    'ex_push_up',
    'ex_bodyweight_glute_bridge',
    'ex_plank',
    'ex_mountain_climber'
  ])
})

test('parseFirstWorkoutIds：声明被删/改名 → 空列表（门禁据此报红，不退化成 no-op）', function () {
  assert.deepEqual(parseFirstWorkoutIds(HARMONY_IDS_SRC, 'NOT_THERE'), [])
  assert.deepEqual(parseFirstWorkoutIds('', 'EXERCISE_IDS'), [])
})

test('checkFirstWorkoutIdsParity：两端一致且 id 都在种子里 → 绿', function () {
  const seed = parseContentSeedIds(SEED)
  assert.equal(seed.size, 4)
  const findings = checkFirstWorkoutIdsParity(
    parseFirstWorkoutIds(HARMONY_IDS_SRC, 'FIRST_WORKOUT_EXERCISE_IDS'),
    parseFirstWorkoutIds(ANDROID_IDS_SRC, 'EXERCISE_IDS'),
    seed
  )
  assert.deepEqual(findings, [])
})

test('checkFirstWorkoutIdsParity：一端少一个 id → 红（点出数量差）', function () {
  const findings = checkFirstWorkoutIdsParity(
    ['ex_push_up', 'ex_bodyweight_glute_bridge', 'ex_plank', 'ex_mountain_climber'],
    ['ex_push_up', 'ex_bodyweight_glute_bridge', 'ex_plank'],
    parseContentSeedIds(SEED)
  )
  assert.ok(findings.some((f) => /首练卡动作数量不一致：鸿蒙 4 个、安卓 3 个/.test(f)), findings.join(' / '))
})

test('checkFirstWorkoutIdsParity：顺序不同 → 红（顺序即卡片动作顺序）', function () {
  const findings = checkFirstWorkoutIdsParity(
    ['ex_push_up', 'ex_bodyweight_glute_bridge', 'ex_plank', 'ex_mountain_climber'],
    ['ex_plank', 'ex_push_up', 'ex_bodyweight_glute_bridge', 'ex_mountain_climber'],
    parseContentSeedIds(SEED)
  )
  assert.ok(findings.some((f) => /第 1 个动作 id 不一致/.test(f)), findings.join(' / '))
})

test('checkFirstWorkoutIdsParity：两端写得一样但 id 拼错 → 红（回查内容库种子）', function () {
  const typo = ['ex_pushup', 'ex_bodyweight_glute_bridge', 'ex_plank', 'ex_mountain_climber']
  const findings = checkFirstWorkoutIdsParity(typo, typo.slice(), parseContentSeedIds(SEED))
  assert.ok(
    findings.some((f) => /「ex_pushup」不在内容库种子里/.test(f)),
    findings.join(' / ')
  )
})

test('checkFirstWorkoutIdsParity：种子解析出空集 → 红（不允许当成「都对得上」）', function () {
  const ids = ['ex_push_up', 'ex_bodyweight_glute_bridge', 'ex_plank', 'ex_mountain_climber']
  const findings = checkFirstWorkoutIdsParity(ids, ids.slice(), null)
  assert.equal(findings.length, 1)
  assert.match(findings[0], /内容库种子解析出 0 个 exerciseId/)
})
