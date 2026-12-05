// check-telemetry-sql.test.mjs —— 埋点契约的离线静态断言（node:test，零依赖）
//
// 背景：CI 没有 postgres，`server/supabase/migrations/20261205000000_telemetry_events.sql`
// 的行为（RLS、守卫、开关）无法在 CI 里实跑。本测试用静态断言把「契约里最容易悄悄失效的几条」
// 固定成红绿，充当迁移的可读化护栏：
//   1. 事件清单与 props 白名单 = 双端目录（鸿蒙 TelemetryEventCatalog.ets 是解析锚点）
//   2. 客户端权限口径：RLS 开启 + 只有一条 insert 策略 + 没有 select/update/delete 策略
//   3. 隐私红名单存在（planId / sessionId / 设备标识 / 身体数据 / 自由文本）
//   4. 开关默认关闭，且重复执行不会把已开的开关改回、也不会把已关的打开
//   5. 保留期函数默认 180 天
//   6. 幂等写法（create table if not exists / drop policy if exists）
//
// 「解析欠量即红」是这些断言的前提：正则失配让计数对不上时判红，不是静默通过。
//
// 实跑验证（需要真实 Postgres）另有一份一次性脚本记录在交付说明里；本文件只保证 CI 不失守。

import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

import {
  parseServerTelemetry,
  parseHarmonyTelemetry
} from '../apps/harmony/tools/check-parity.mjs'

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

/** 非法载荷的硬拒原因清单——客户端 400 的 message 里就是这个集合。 */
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

test('事件清单 = 约定的 6 个，且不含 launch', function () {
  const server = parseServerTelemetry(sql)
  assert.notEqual(server, null, '白名单函数结构变了，解析失败')
  assert.deepEqual([...server.keys()].sort(), [...EXPECTED_EVENTS].sort())
  const knownBody = sql.match(/function public\.telemetry_known_events\(\)[\s\S]*?\$\$;/)[0]
  const allowBody = sql.match(/function public\.telemetry_event_props_allowlist[\s\S]*?\$\$;/)[0]
  assert.equal(knownBody.includes("'launch'"), false, 'launch 已从事件清单删除，不要加回去')
  assert.equal(allowBody.includes("'launch'"), false, 'launch 不得进 props 白名单')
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
    assert.equal(
      eventPolicies[0].includes(verb),
      false,
      `事件表不得有 ${verb} 策略（客户端不能读、不能改、不能删）`
    )
  }
  assert.equal(/create policy [^;]*to anon/.test(sql), false, '不开放匿名写入')
  assert.match(sql, /revoke all on public\.telemetry_events from public/)
  assert.match(sql, /revoke select, update, delete, truncate, references, trigger on public\.telemetry_events from authenticated/)
})

test('隐私红线：红名单覆盖账号、身体数据、计划/会话、设备标识与自由文本', function () {
  const forbidden = sql.match(/function public\.telemetry_forbidden_props\(\)[\s\S]*?\$\$;/)
  assert.notEqual(forbidden, null, '缺 telemetry_forbidden_props()')
  for (const key of FORBIDDEN_KEYS) {
    assert.equal(forbidden[0].includes(`'${key}'`), true, `红名单缺「${key}」`)
  }
})

test('开关默认关闭，且迁移重复执行不会翻转既有开关', function () {
  assert.match(sql, /enabled\s+boolean not null default false/)
  assert.match(sql, /values \(true, false\)\s*\n?on conflict \(singleton\) do nothing/)
  assert.equal(/update public\.telemetry_config set enabled = true/.test(sql), false, '迁移不得把开关打开')
  assert.match(sql, /if v_enabled is not true then\s*\n\s*return null;/, '开关关闭时必须静默丢行（不落库）')
})

test('保留期：清理函数默认 180 天', function () {
  assert.match(sql, /create or replace function public\.telemetry_purge\(p_keep_days integer default 180\)/)
  assert.match(sql, /make_interval\(days => v_keep\)/)
})

test('幂等写法：建表 if not exists、策略先 drop 后 create、触发器先 drop 后 create', function () {
  const creates = sql.match(/create table (?!if not exists)[^;]*;/g) ?? []
  assert.deepEqual(creates, [], `建表必须带 if not exists，实际缺：${creates.join(' / ')}`)
  assert.match(sql, /drop policy if exists "telemetry_events_insert_authenticated"/)
  assert.match(sql, /drop trigger if exists trg_telemetry_guard_ingest/)
  assert.match(sql, /insert into public\.telemetry_config[\s\S]*?on conflict \(singleton\) do nothing/)
})

test('非法载荷是硬拒（RAISE P0001 + telemetry_reject: 前缀），不是静默丢', function () {
  assert.match(
    sql,
    /raise exception using\s*errcode = 'P0001',\s*message = 'telemetry_reject:' \|\| p_reason/,
    '硬拒必须用固定 SQLSTATE 与固定 message 前缀（日志与客户端 400 都靠它对齐）'
  )
  assert.match(sql, /create or replace function public\.telemetry_reject\(p_reason text/)
  const rejects = sql.match(/perform public\.telemetry_reject\(/g) ?? []
  assert.ok(rejects.length >= REJECT_REASONS.length, `拒绝出口过少（${rejects.length}），疑似漏了分支`)
  for (const reason of REJECT_REASONS) {
    assert.equal(sql.includes(`'${reason}'`), true, `守卫缺拒绝原因「${reason}」`)
  }
  // 拒绝不得落任何账本表：硬拒会回滚同事务计数，写「拒绝表」只会造出假数据
  assert.equal(/create table[^;]*telemetry_rejections/.test(sql), false, '不得建拒绝账本表（硬拒时它写不进去）')
  assert.equal(/insert into public\.telemetry_rejections/.test(sql), false)
})

test('静默丢行只允许出现在开关关闭分支，其余一律报警', function () {
  const switchBranch = sql.match(/if v_enabled is not true then\s*\n\s*return null;/)
  assert.notEqual(switchBranch, null, '开关关闭时必须静默成功（产品开关，不是非法载荷）')
  const silentDrops = sql.match(/if v_enabled is not true then\s*\n\s*return null;/g) ?? []
  assert.equal(silentDrops.length, 1, '静默丢行只允许一处')
  // 其余 return null 必须紧跟在硬拒之后（perform telemetry_reject 的下一句）
  const orphans = [...sql.matchAll(/return null;/g)].length - silentDrops.length
  const rejects = (sql.match(/perform public\.telemetry_reject\(/g) ?? []).length
  assert.equal(orphans, rejects, `有 ${orphans - rejects} 处 return null 没走硬拒（= 静默丢脏载荷）`)
})
