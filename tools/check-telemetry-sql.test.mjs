// check-telemetry-sql.test.mjs —— 埋点契约的离线静态断言（node:test，零依赖）
//
// 背景：CI 没有 postgres，`server/supabase/migrations/20261205000000_telemetry_events.sql`
// 的行为（RLS、守卫、开关、批量回执）无法在 CI 里实跑。本测试用静态断言把「契约里最容易
// 悄悄失效的几条」固定成红绿：
//   1. 事件清单与 props 白名单 = 双端目录（鸿蒙 TelemetryEventCatalog.ets 是解析锚点）
//   2. 非法载荷 = 行级丢弃 + 记账（RETURN NULL），不是 raise、也不是静默丢
//   3. 拒绝表只存 reason + 条数，不含任何客户端载荷（隐私校验分支不许把隐私收下来）
//   4. 批量入口的逐行回执（accepted/rejected/dropped/reasons/results）与登录态自检
//   5. 客户端权限口径：RLS 开启 + 只有一条 insert 策略 + 没有 select/update/delete 策略
//   6. 开关默认关闭，且重复执行不会翻转既有开关
//   7. 保留期函数默认 180 天；建表/策略/触发器幂等
//
// 「解析欠量即红」是这些断言的前提：正则失配让计数对不上时判红，不是静默通过。
// 行为验证（真 Postgres）另有一份一次性脚本；本文件只保证 CI 不失守。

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

test('非法载荷 = 行级丢弃 + 记账，不是 raise、也不是静默丢', function () {
  const guard = fnBody('telemetry_guard_ingest')
  assert.equal(/raise exception/i.test(guard), false, '守卫里不得 raise（一条非法会炸掉整批合法事件）')
  const rejects = guard.match(/perform public\.telemetry_record_rejection\('/g) ?? []
  assert.ok(rejects.length >= REJECT_REASONS.length, `拒绝出口过少（${rejects.length}），疑似漏了分支`)
  for (const reason of REJECT_REASONS) {
    assert.equal(guard.includes(`'${reason}'`), true, `守卫缺拒绝原因「${reason}」`)
  }
  // 记账出口只收 reason：不许把任何载荷带进拒绝表
  assert.match(fnBody('telemetry_record_rejection'), /telemetry_record_rejection\(p_reason text\)/)
  assert.match(fnBody('telemetry_record_rejection'), /insert into public\.telemetry_rejections \(reason, event_count\) values \(p_reason, 1\)/)
  // 逐行回执靠事务级标记，取不到就会把「被拒」误报成「开关关闭」
  assert.match(fnBody('telemetry_record_rejection'), /set_config\('telemetry\.last_reject', p_reason, true\)/)
})

test('开关关闭是唯一静默丢行分支（不计拒绝、不报错）', function () {
  const guard = fnBody('telemetry_guard_ingest')
  assert.match(guard, /if v_enabled is not true then\s*\n\s*return null;/)
  const nullReturns = (guard.match(/return null;/g) ?? []).length
  const rejects = (guard.match(/perform public\.telemetry_record_rejection\('/g) ?? []).length
  assert.equal(nullReturns, rejects + 1, '除开关分支外，每个丢弃都必须先记账（否则就是静默丢）')
  // 开关分支里不得记账
  const switchBranch = guard.slice(guard.indexOf('if v_enabled is not true then'), guard.indexOf('-- ② 事件名白名单'))
  assert.equal(switchBranch.includes('telemetry_record_rejection'), false, '开关关闭不是非法载荷，不得计拒绝')
})

test('拒绝表只存 reason + 条数，没有任何载荷列', function () {
  const table = sql.match(/create table if not exists public\.telemetry_rejections \(([\s\S]*?)\n\);/)[1]
  const columns = [...table.matchAll(/^\s*([a-z_]+)\s+(?:bigserial|text|integer|timestamptz)/gm)].map((m) => m[1])
  assert.deepEqual(columns, ['id', 'reason', 'event_count', 'reported_at'])
  assert.equal(/jsonb/.test(table), false, '拒绝表不得有 jsonb 列（那等于把客户端原文存下来）')
  // 直接把载荷值拼进 SQL 的写法一律禁止
  assert.equal(/new\.props\s*->>/.test(sql), false, 'SQL 里不得摘取 props 的值（可能是隐私文本）')
  assert.equal(/left\(new\.event_name/.test(sql), false, 'SQL 里不得摘取非法事件名本身')
})

test('批量入口 telemetry_ingest：登录态、逐行隔离、回执带 accepted/rejected/dropped/results', function () {
  const body = fnBody('telemetry_ingest')
  assert.match(body, /security definer/)
  assert.match(body, /if auth\.uid\(\) is null then\s*\n\s*raise exception using errcode = '42501'/, '函数体必须自查登录态（security definer 不能裸奔）')
  assert.match(body, /exception when others then/, '结构/类型错误必须逐行兜住，不能炸整批')
  assert.match(body, /get diagnostics v_rows = row_count/, '丢弃与否靠 row_count 判定')
  assert.match(body, /current_setting\('telemetry\.last_reject', true\)/, '被拒与否靠事务级标记判定')
  assert.match(body, /v_total > 50/, '批量上限 50 条')
  assert.match(body, /octet_length\(v_event::text\) > 4096/, '单条载荷上限 4KB')
  for (const field of ['accepted', 'rejected', 'dropped', 'reasons', 'results']) {
    assert.match(body, new RegExp(`'${field}', v_`), `回执缺字段 ${field}`)
  }
  assert.match(body, /'status', 'accepted'/)
  assert.match(body, /'status', 'rejected', 'reason'/)
  assert.match(body, /'status', 'dropped'/)
  assert.match(sql, /grant execute on function public\.telemetry_ingest\(jsonb\) to authenticated/)
  assert.match(sql, /revoke all on function public\.telemetry_ingest\(jsonb\) from anon/)
  assert.match(sql, /revoke all on public\.telemetry_rejections from authenticated/)
})

test('开关默认关闭，且迁移重复执行不会翻转既有开关', function () {
  assert.match(sql, /enabled\s+boolean not null default false/)
  assert.match(sql, /values \(true, false\)\s*\n?on conflict \(singleton\) do nothing/)
  assert.equal(/update public\.telemetry_config set enabled = true/.test(sql), false, '迁移不得把开关打开')
})

test('保留期：清理函数默认 180 天，事件表与拒绝表都清', function () {
  const body = fnBody('telemetry_purge')
  assert.match(sql, /create or replace function public\.telemetry_purge\(p_keep_days integer default 180\)/)
  assert.match(body, /make_interval\(days => v_keep\)/)
  assert.match(body, /delete from public\.telemetry_events/)
  assert.match(body, /delete from public\.telemetry_rejections/)
})

test('幂等写法：建表 if not exists、策略先 drop 后 create、触发器先 drop 后 create', function () {
  const creates = sql.match(/create table (?!if not exists)[^;]*;/g) ?? []
  assert.deepEqual(creates, [], `建表必须带 if not exists，实际缺：${creates.join(' / ')}`)
  assert.match(sql, /drop policy if exists "telemetry_events_insert_authenticated"/)
  assert.match(sql, /drop trigger if exists trg_telemetry_guard_ingest/)
  assert.match(sql, /insert into public\.telemetry_config[\s\S]*?on conflict \(singleton\) do nothing/)
})
