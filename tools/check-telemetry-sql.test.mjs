// check-telemetry-sql.test.mjs —— 埋点契约的离线静态断言（node:test，零依赖）
//
// 背景：CI 没有 postgres，`server/supabase/migrations/20261205000000_telemetry_events.sql`
// 的行为（RLS、守卫、开关、批量回执）无法在 CI 里实跑。本测试用静态断言把「契约里最容易
// 悄悄失效的几条」固定成红绿：
//   1. 事件清单与 props 白名单 = 双端目录（鸿蒙 TelemetryEventCatalog.ets 是解析锚点）
//   2. 非法载荷 = 行级丢弃 + 记账（RETURN NULL），不是 raise、也不是静默丢
//   3. detail 只放形状（键名/长度/类型），不存客户端值
//   4. 客户端只走 PostgREST 直写（不加 RPC / Edge Function），且整数型 props 有闭区间
//   5. contracts/telemetry-events.json 是由迁移白名单生成的，与 SQL 不一致即红
//   5. 客户端权限口径：RLS 开启 + 只有一条 insert 策略 + 没有 select/update/delete 策略
//   6. 开关默认关闭，且重复执行不会翻转既有开关
//   7. 保留期函数默认 180 天；建表/策略/触发器幂等
//
// 「解析欠量即红」是这些断言的前提：正则失配让计数对不上时判红，不是静默通过。
// 行为验证（真 Postgres 上跑 RLS / 硬拒 / 区间 / 开关 / 保留期）在仓内：
//   tools/telemetry-pgcheck/  （dev-only，需 npm i；CI 不跑它，本文件只保证 CI 不失守）

import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

import {
  parseServerTelemetry,
  parseHarmonyTelemetry
} from '../apps/harmony/tools/check-parity.mjs'
import { buildCatalog, serializeCatalog } from './export-telemetry-catalog.mjs'

const root = resolve(import.meta.dirname, '..')
const sql = readFileSync(
  resolve(root, 'server/supabase/migrations/20261205000000_telemetry_events.sql'),
  'utf8'
)
const harmonyCatalog = readFileSync(
  resolve(root, 'apps/harmony/entry/src/main/ets/common/services/TelemetryEventCatalog.ets'),
  'utf8'
)

/** 期望的 6 个事件名（删掉 launch；不要加回去）。 */
const EXPECTED_EVENTS = [
  'login_success',
  'home_empty_state_shown',
  'plan_enabled',
  'workout_started',
  'workout_completed',
  'review_viewed'
]

/** 守卫里的拒绝原因——客户端 400 之外，批量回执的 reason 也是这个集合。 */
const REJECT_REASONS = [
  'event_name_not_allowed',
  'platform_not_allowed',
  'install_id_invalid',
  'app_version_invalid',
  'occurred_at_out_of_range',
  'props_not_object',
  'privacy_forbidden_key',
  'props_key_not_allowed',
  'props_value_not_allowed'
]

/** 隐私红线必须出现在红名单里的键（服务端小写比对，故这里用小写）。 */
const FORBIDDEN_KEYS = [
  'userid', 'phone', 'email', 'nickname', 'height', 'weight', 'bodyfat', 'measurements',
  'planid', 'sessionid', 'weight_kg', 'reps', 'sets', 'duration',
  'oaid', 'aaid', 'udid', 'deviceid'
]

/** 取迁移里某个函数定义体（从 `function public.<name>` 到下一个 `$$;`）。 */
function fnBody(name) {
  const start = sql.indexOf(`function public.${name}(`)
  assert.ok(start >= 0, `迁移里找不到函数 ${name}`)
  const end = sql.indexOf('$$;', start)
  assert.ok(end > start, `函数 ${name} 的定义体没有正常结束`)
  return sql.slice(start, end)
}

test('事件清单 = 约定的 6 个，且不含 launch', function () {
  const server = parseServerTelemetry(sql)
  assert.notEqual(server, null, '白名单函数结构变了，解析失败')
  assert.deepEqual([...server.keys()].sort(), [...EXPECTED_EVENTS].sort())
  assert.equal([...server.keys()].includes('launch'), false, 'launch 已从事件清单删除，不要加回去')
  assert.equal(/\(\s*'launch'/.test(fnBody('telemetry_event_props_allowlist')), false)
})

test('props 白名单与鸿蒙目录逐事件、逐键、逐值一致', function () {
  const server = parseServerTelemetry(sql)
  const harmony = parseHarmonyTelemetry(harmonyCatalog)

  assert.equal(harmony.size, EXPECTED_EVENTS.length, '鸿蒙目录事件数与约定不符（解析或清单变了）')
  for (const [name, props] of harmony) {
    const serverProps = server.get(name)
    assert.notEqual(serverProps, undefined, `服务端白名单缺事件「${name}」`)
    assert.deepEqual([...serverProps.keys()].sort(), [...props.keys()].sort(), `事件「${name}」的 props 键不一致`)
    for (const [key, values] of props) {
      if (values.length === 0) continue // 数值型键（exercise_count）无枚举
      assert.deepEqual(serverProps.get(key).slice().sort(), values.slice().sort(), `「${name}.${key}」枚举值不一致`)
    }
  }
})

test('客户端权限口径：RLS 开启、只有 insert 策略、没有读/改/删策略', function () {
  assert.match(sql, /alter table public\.telemetry_events enable row level security/)
  assert.match(
    sql,
    /create policy "telemetry_events_insert_authenticated"[\s\S]{0,200}?for insert[\s\S]{0,80}?to authenticated[\s\S]{0,80}?with check \(auth\.uid\(\) is not null\)/,
    'insert 策略必须 to authenticated 且要求登录态'
  )
  const policyCreates = sql.match(/create policy [\s\S]*?;/g) ?? []
  const eventPolicies = policyCreates.filter((stmt) => stmt.includes('telemetry_events'))
  assert.equal(eventPolicies.length, 1, `telemetry_events 只允许一条策略，实际 ${eventPolicies.length} 条`)
  for (const verb of ['for select', 'for update', 'for delete', 'for all']) {
    assert.equal(eventPolicies[0].includes(verb), false, `事件表不得有 ${verb} 策略（客户端不能读、不能改、不能删）`)
  }
  assert.equal(/create policy [^;]*to anon/.test(sql), false, '不开放匿名写入')
  assert.match(sql, /revoke all on public\.telemetry_events from public/)
  assert.match(sql, /revoke select, update, delete, truncate, references, trigger on public\.telemetry_events from authenticated/)
})

test('隐私红线：红名单覆盖账号、身体数据、计划/会话、设备标识与自由文本', function () {
  const body = fnBody('telemetry_forbidden_props')
  for (const key of FORBIDDEN_KEYS) {
    assert.equal(body.includes(`'${key}'`), true, `红名单缺「${key}」`)
  }
})

test('非法载荷 = 硬拒（RAISE P0001 + telemetry_reject: 前缀），不静默丢', function () {
  assert.match(
    sql,
    /raise exception using\s*errcode = 'P0001',\s*message = 'telemetry_reject:' \|\| p_reason/,
    '硬拒必须用固定 SQLSTATE 与固定 message 前缀（日志与客户端 400 都靠它对齐）'
  )
  const guard = fnBody('telemetry_guard_ingest')
  const rejects = guard.match(/perform public\.telemetry_reject\(/g) ?? []
  assert.ok(rejects.length >= REJECT_REASONS.length, `拒绝出口过少（${rejects.length}），疑似漏了分支`)
  for (const reason of REJECT_REASONS) {
    assert.equal(guard.includes(`'${reason}'`), true, `守卫缺拒绝原因「${reason}」`)
  }
  // 硬拒会连带回滚同事务计数，所以**不得**存在拒绝账本表（写了也是假数据）
  assert.equal(/create table[^;]*telemetry_rejections/.test(sql), false, '不得建拒绝表（硬拒时它写不进去）')
  assert.equal(/public\.telemetry_rejections/.test(sql), false, '不得残留拒绝表引用')
})

test('开关关闭是唯一静默丢行分支（不硬拒、不报错）', function () {
  const guard = fnBody('telemetry_guard_ingest')
  assert.match(guard, /if v_enabled is not true then\s*\n\s*return null;/)
  const nullReturns = (guard.match(/return null;/g) ?? []).length
  const rejects = (guard.match(/perform public\.telemetry_reject\(/g) ?? []).length
  assert.equal(nullReturns, rejects + 1, '除开关分支外，其余不可能走到 return null（都 raise 了）')
  // 开关分支里不得硬拒
  const switchBranch = guard.slice(guard.indexOf('if v_enabled is not true then'), guard.indexOf('-- ② 事件名白名单'))
  assert.equal(switchBranch.includes('telemetry_reject'), false, '开关关闭不是非法载荷，不得报错（否则客户端会把埋点当故障重试）')
})

test('拒绝 detail 只放形状，不存客户端值', function () {
  const SHAPE_KEYS = ['event_name_length', 'platform_length', 'install_id_length', 'app_version_length', 'occurred_at', 'props_type', 'keys', 'key', 'type', 'value_length', 'reason']
  const keys = [...sql.matchAll(/jsonb_build_object\(([\s\S]*?)\)\);/g)].flatMap((m) =>
    [...m[1].matchAll(/'([a-z_]+)'\s*,/g)].map((k) => k[1])
  )
  assert.ok(keys.length > 0, '没解析到任何 detail 键，断言失灵了')
  for (const key of keys) {
    assert.equal(SHAPE_KEYS.includes(key), true, `detail 里的键「${key}」不在形状白名单（可能存了客户端值）`)
  }
  assert.equal(/new\.props\s*->>/.test(sql), false, 'detail 不得拼 props 的值（可能是隐私文本）')
  assert.equal(/left\(new\.event_name/.test(sql), false, 'detail 不得拼非法事件名本身')
  assert.equal(/jsonb_build_object\('value'/.test(sql), false, 'detail 不得带 value 字段')
})

test('整数型 props 有闭区间，下限为 1（exercise_count = 0 必须非法）', function () {
  const bounds = fnBody('telemetry_event_prop_bounds')
  assert.match(
    bounds,
    /\('workout_completed',\s*'exercise_count',\s*array\[1,\s*500\]\)/,
    'exercise_count 必须是 [1, 500]——0 与 NULL 一样无意义'
  )
  const guard = fnBody('telemetry_guard_ingest')
  assert.match(guard, /v_bounds := public\.telemetry_event_prop_bounds\(/)
  assert.match(guard, /v_raw::numeric < v_bounds\[1\]/, '守卫必须按区间下界判定，不能只判上界')
  assert.match(guard, /v_raw::numeric > v_bounds\[2\]/)
  assert.equal(/v_raw::numeric > 500/.test(guard), false, '不得在守卫里硬写上限（区间只在 bounds 函数里）')
})

test('客户端只走 PostgREST 直写：不加 RPC / Edge Function / 拒绝表', function () {
  assert.equal(/create (or replace )?function public\.telemetry_ingest/.test(sql), false, '按产品裁定不加 RPC 层')
  assert.equal(/telemetry_ingest/.test(sql), false, '不得残留 RPC 引用')
  assert.equal(/set_config\('telemetry\.last_reject'/.test(sql), false, '逐行回执的标记机制应随 RPC 一起移除')
  assert.match(sql, /grant insert on public\.telemetry_events to authenticated/)
})

test('导出物 contracts/telemetry-events.json 与 SQL 白名单逐字段一致（不手改）', function () {
  const committed = readFileSync(resolve(root, 'contracts/telemetry-events.json'), 'utf8')
  assert.equal(
    committed,
    serializeCatalog(buildCatalog(sql)),
    '契约导出物与迁移白名单不一致：跑 node tools/export-telemetry-catalog.mjs 重新生成'
  )
  const catalog = JSON.parse(committed)
  assert.deepEqual(catalog.events.map((e) => e.name), EXPECTED_EVENTS, '导出物的事件集合/顺序必须与契约一致')
  const exerciseCount = catalog.events
    .find((e) => e.name === 'workout_completed')
    .props.find((p) => p.key === 'exercise_count')
  assert.deepEqual(exerciseCount, { key: 'exercise_count', type: 'integer', min: 1, max: 500 })
})

test('开关默认关闭，且迁移重复执行不会翻转既有开关', function () {
  assert.match(sql, /enabled\s+boolean not null default false/)
  assert.match(sql, /values \(true, false\)\s*\n?on conflict \(singleton\) do nothing/)
  assert.equal(/update public\.telemetry_config set enabled = true/.test(sql), false, '迁移不得把开关打开')
})

test('保留期：清理函数默认 180 天', function () {
  const body = fnBody('telemetry_purge')
  assert.match(sql, /create or replace function public\.telemetry_purge\(p_keep_days integer default 180\)/)
  assert.match(body, /make_interval\(days => v_keep\)/)
  assert.match(body, /delete from public\.telemetry_events/)
})

test('幂等写法：建表 if not exists、策略先 drop 后 create、触发器先 drop 后 create', function () {
  const creates = sql.match(/create table (?!if not exists)[^;]*;/g) ?? []
  assert.deepEqual(creates, [], `建表必须带 if not exists，实际缺：${creates.join(' / ')}`)
  assert.match(sql, /drop policy if exists "telemetry_events_insert_authenticated"/)
  assert.match(sql, /drop trigger if exists trg_telemetry_guard_ingest/)
  assert.match(sql, /insert into public\.telemetry_config[\s\S]*?on conflict \(singleton\) do nothing/)
})
