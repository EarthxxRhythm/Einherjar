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
  checkFirstWorkoutIdsParity,
  parseContractTelemetry,
  checkTelemetryContractParity,
  parsePolicyEventNames,
  checkPolicyTelemetryParity,
  parseLoginMethodTable,
  checkLoginMethodParity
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

// ── 埋点契约单一真源（第 8 项） ──────────────────────────────────

const CONTRACT_JSON = JSON.stringify({
  version: 1,
  source: 'server/supabase/migrations/20261205000000_telemetry_events.sql',
  events: [
    { name: 'login_success', props: [{ key: 'method', type: 'enum', values: ['phone', 'email'] }] },
    { name: 'home_empty_state_shown', props: [] },
    { name: 'workout_completed', props: [{ key: 'exercise_count', type: 'integer', min: 1, max: 200 }] }
  ]
})

/** 与服务端 / 两端解析结果同形状的一份「契约」Map。 */
function contractMap() {
  return new Map([
    ['login_success', new Map([['method', ['phone', 'email']]])],
    ['home_empty_state_shown', new Map()],
    ['workout_completed', new Map([['exercise_count', []]])]
  ])
}

test('parseContractTelemetry：事件 / props 键 / 枚举值逐项取出，数值型键归一为空数组', function () {
  const parsed = parseContractTelemetry(CONTRACT_JSON)
  assert.notEqual(parsed, null)
  assert.deepEqual([...parsed.keys()], ['login_success', 'home_empty_state_shown', 'workout_completed'])
  assert.deepEqual(parsed.get('login_success').get('method'), ['phone', 'email'])
  assert.deepEqual(parsed.get('workout_completed').get('exercise_count'), [])
  assert.equal(parsed.get('home_empty_state_shown').size, 0)
})

test('parseContractTelemetry：不是 JSON / 没有 events / 事件缺 name → null（不退化成空绿）', function () {
  assert.equal(parseContractTelemetry(''), null)
  assert.equal(parseContractTelemetry('not json'), null)
  assert.equal(parseContractTelemetry('{"version":1}'), null)
  assert.equal(parseContractTelemetry('{"events":[{"props":[]}]}'), null)
  assert.equal(parseContractTelemetry('{"events":[{"name":"a","props":[{}]}]}'), null)
})

test('checkTelemetryContractParity：三方都与契约一致 → 绿', function () {
  const findings = checkTelemetryContractParity(contractMap(), contractMap(), contractMap(), contractMap())
  assert.deepEqual(findings, [])
})

test('checkTelemetryContractParity：契约有、某端缺事件 → 红（点出是哪一端）', function () {
  const android = contractMap()
  android.delete('login_success')
  const findings = checkTelemetryContractParity(contractMap(), contractMap(), contractMap(), android)
  assert.deepEqual(findings, ['契约登记了埋点事件「login_success」，安卓目录缺'])
})

test('checkTelemetryContractParity：某端多一个事件 → 红（契约未登记）', function () {
  const harmony = contractMap()
  harmony.set('launch', new Map())
  const findings = checkTelemetryContractParity(contractMap(), contractMap(), harmony, contractMap())
  assert.deepEqual(findings, ['埋点事件「launch」只在鸿蒙目录有，contracts/telemetry-events.json 未登记'])
})

test('checkTelemetryContractParity：枚举值漂移 → 红（双向点名）', function () {
  const server = contractMap()
  server.get('login_success').set('method', ['phone', 'email', 'wechat'])
  const findings = checkTelemetryContractParity(contractMap(), server, contractMap(), contractMap())
  assert.deepEqual(findings, ['埋点「login_success.method」取值「wechat」只在服务端 SQL有，契约未登记'])
})

test('checkTelemetryContractParity：props 键多一个 → 红', function () {
  const android = contractMap()
  android.get('workout_completed').set('duration', [])
  const findings = checkTelemetryContractParity(contractMap(), contractMap(), contractMap(), android)
  assert.deepEqual(findings, ['埋点「workout_completed」的 props 键「duration」只在安卓目录有，契约未登记'])
})

test('checkTelemetryContractParity：契约解析失败 → 红（单一真源失效不当成通过）', function () {
  const findings = checkTelemetryContractParity(null, contractMap(), contractMap(), contractMap())
  assert.equal(findings.length, 1)
  assert.match(findings[0], /contracts\/telemetry-events\.json 解析出 0 个事件/)
})

test('checkTelemetryContractParity：某一侧解析失败 → 红，不静默跳过', function () {
  const findings = checkTelemetryContractParity(contractMap(), null, contractMap(), contractMap())
  assert.equal(findings.length, 1)
  assert.match(findings[0], /服务端 SQL解析失败/)
})

// ── 隐私政策 ↔ 埋点契约（第 9 项） ──────────────────────────────

const POLICY_ZH = [
  '| 事件 | 含义 |',
  '|---|---|',
  '| login_success | 登录成功 |',
  '| home_empty_state_shown | 首页呈现「尚无今日计划」状态 |',
  '| workout_completed | 完成一次训练（附完成动作数）|',
  '| 训练数据同步 | 真实生效 |',
  '| 匿名使用数据 | 真实生效：默认关闭 |'
].join('\n')

const POLICY_MD = [
  '| 事件 | 含义 |',
  '|---|---|',
  '| `login_success` | 登录成功 |',
  '| `workout_completed` | 完成一次训练 |'
].join('\n')

/** 与 POLICY_ZH 同集的一份契约。 */
function policyContract() {
  return new Map([
    ['login_success', new Map([['method', ['phone']]])],
    ['home_empty_state_shown', new Map()],
    ['workout_completed', new Map([['exercise_count', []]])]
  ])
}

test('parsePolicyEventNames：只取事件名那一列，表格外的中文行与表头不算', function () {
  const names = parsePolicyEventNames(POLICY_ZH)
  assert.deepEqual([...names].sort(), ['home_empty_state_shown', 'login_success', 'workout_completed'])
  // 主真源 md 里事件名包在反引号里，也要取到
  assert.deepEqual([...parsePolicyEventNames(POLICY_MD)].sort(), ['login_success', 'workout_completed'])
  assert.equal(parsePolicyEventNames('').size, 0)
  assert.equal(parsePolicyEventNames('没有表格').size, 0)
})

test('checkPolicyTelemetryParity：政策与契约同集 → 绿', function () {
  const findings = checkPolicyTelemetryParity(policyContract(), [
    { label: '鸿蒙政策', names: parsePolicyEventNames(POLICY_ZH) }
  ])
  assert.deepEqual(findings, [])
})

test('checkPolicyTelemetryParity：实现了但政策没披露 → 红（上线即违规）', function () {
  const names = parsePolicyEventNames(POLICY_ZH)
  names.delete('home_empty_state_shown')
  const findings = checkPolicyTelemetryParity(policyContract(), [{ label: '鸿蒙政策', names: names }])
  assert.deepEqual(findings, ['埋点事件「home_empty_state_shown」在契约里，但鸿蒙政策未向用户披露（上线即违规）'])
})

test('checkPolicyTelemetryParity：政策披露了但事件不存在 → 红（对用户承诺了不存在的采集）', function () {
  const names = parsePolicyEventNames(POLICY_ZH)
  names.add('review_viewed')
  const findings = checkPolicyTelemetryParity(policyContract(), [{ label: '安卓政策（中文）', names: names }])
  assert.deepEqual(findings, ['安卓政策（中文） 向用户披露了埋点事件「review_viewed」，但契约与两端都没有这个事件'])
})

test('checkPolicyTelemetryParity：政策解析出 0 个事件 → 红（不退化成通过）', function () {
  const findings = checkPolicyTelemetryParity(policyContract(), [{ label: '政策主真源', names: new Set() }])
  assert.equal(findings.length, 1)
  assert.match(findings[0], /政策主真源 解析出 0 个埋点事件名/)
})

test('checkPolicyTelemetryParity：契约解析失败 → 红', function () {
  const findings = checkPolicyTelemetryParity(null, [{ label: '鸿蒙政策', names: parsePolicyEventNames(POLICY_ZH) }])
  assert.equal(findings.length, 1)
  assert.match(findings[0], /无法与隐私政策比对/)
})

// ── 登录渠道映射表（第 10 项） ──────────────────────────────────

const HARMONY_LOGIN_SRC = `export const LOGIN_METHOD_TABLE: string[][] = [
  ['phone_code', 'phone'],
  ['email_password', 'email'],
  ['wechat', 'wechat']
]`

const ANDROID_LOGIN_SRC = `    val TABLE: List<Pair<String, String>> = listOf(
        "phone_code" to "phone",
        "email_password" to "email",
        "wechat" to "wechat",
    )`

test('parseLoginMethodTable：两种写法都能逐对取出', function () {
  assert.deepEqual(parseLoginMethodTable(HARMONY_LOGIN_SRC), [
    ['phone_code', 'phone'],
    ['email_password', 'email'],
    ['wechat', 'wechat']
  ])
  assert.deepEqual(parseLoginMethodTable(ANDROID_LOGIN_SRC), [
    ['phone_code', 'phone'],
    ['email_password', 'email'],
    ['wechat', 'wechat']
  ])
  assert.deepEqual(parseLoginMethodTable('没有任何表'), [])
})

test('checkLoginMethodParity：两端同值 → 绿', function () {
  const findings = checkLoginMethodParity(
    parseLoginMethodTable(HARMONY_LOGIN_SRC),
    parseLoginMethodTable(ANDROID_LOGIN_SRC)
  )
  assert.deepEqual(findings, [])
})

test('checkLoginMethodParity：一端多一个渠道 → 红', function () {
  const findings = checkLoginMethodParity(
    parseLoginMethodTable(HARMONY_LOGIN_SRC),
    parseLoginMethodTable(`${ANDROID_LOGIN_SRC}
        "qq" to "qq",`)
  )
  assert.deepEqual(findings, ['登录渠道「qq」只在安卓映射表里，鸿蒙缺'])
})

test('checkLoginMethodParity：同一个渠道映射值不同 → 红（这正是会静默变少的那类不对称）', function () {
  const findings = checkLoginMethodParity(
    parseLoginMethodTable(HARMONY_LOGIN_SRC),
    parseLoginMethodTable(`    val TABLE = listOf(
        "phone_code" to "phone",
        "email_password" to "phone",
        "wechat" to "wechat",
    )`)
  )
  assert.deepEqual(findings, ['登录渠道「email_password」两端映射不一致：鸿蒙「email」 vs 安卓「phone」'])
})

test('checkLoginMethodParity：任一侧解析出 0 条 → 红（不退化成通过）', function () {
  const findings = checkLoginMethodParity(parseLoginMethodTable(HARMONY_LOGIN_SRC), [])
  assert.equal(findings.length, 1)
  assert.match(findings[0], /安卓 LoginMethodTelemetry.kt 解析出 0 条渠道映射/)
})
