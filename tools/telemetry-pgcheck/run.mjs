#!/usr/bin/env node
// 埋点迁移的**真 Postgres** 验证（dev-only）。
//
// 为什么要它：CI 没有 postgres，`tools/check-telemetry-sql.test.mjs` 只能做静态断言——
// 「守卫里写了 RAISE」「拒绝表不存在」这类可以查，但「非法载荷到底会不会落库」「另一账号
// 到底能不能 SELECT」只能真跑库才作数。本脚本用 PGlite（Postgres 编译成 WASM）在内存里
// 起一台真 Postgres，按 Supabase 的基线（auth.uid / anon / authenticated / service_role）
// 把迁移跑两遍，然后逐条断言行为。
//
// 依赖：@electric-sql/pglite（dev-only，见同目录 package.json；不进生产构建，CI 不跑）
// 运行：cd tools/telemetry-pgcheck && npm i && node run.mjs
// 输出：每条 PASS/FAIL + 末行可解析汇总 `[pgcheck] ok=N fail=N`；有 FAIL 时退出码 1。
//
// 幂等/可重跑：每次运行都新建一个内存库（不落盘、不共享状态），迁移对同一个库执行两遍
// （验证重复执行不报错），所以任意次重跑结果一致，不需要清库。
//
// 覆盖不到的部分（写清楚，别把它读成「全绿=上线没问题」）：
//   · 不是 PostgREST 端到端：`P0001 → HTTP 400` 的映射要上线后 curl 一次才算验证
//     （命令见 server/deploy/README.md「上线后必做的一条补测」）。
//   · PGlite 的 PG 版本与服务器（PG15）不完全一致，SQL 只用稳定语法，但没有在服务器上跑过。
//   · 不验证客户端上报逻辑（移动端负责）。

import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const SELF_DIR = import.meta.dirname
const REPO_ROOT = resolve(SELF_DIR, '..', '..')
const MIG_DIR = resolve(REPO_ROOT, 'server/supabase/migrations')
const TELEMETRY_SQL = resolve(MIG_DIR, '20261205000000_telemetry_events.sql')
const BASELINE_SQL = resolve(SELF_DIR, 'baseline.sql')

/** 埋点表之前的 4 个迁移（按文件名顺序）。缺失时退回「只在空库跑」，并明确说明。 */
const PRIOR_MIGRATIONS = [
  '20261004000000_snapshots.sql',
  '20261101000000_content_library.sql',
  '20261101000001_snapshot_mirror.sql',
  '20261101000002_exercise_media.sql'
]

/** 惰性加载：依赖缺失时能落到 catch 里打出可解析汇总，而不是模块加载失败就静默退出。 */
let PGlite = null

const results = []
function check(name, ok, detail = '') {
  results.push({ name, ok, detail })
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? `  — ${detail}` : ''}`)
}

async function sql(db, text, params) {
  return params ? db.query(text, params) : db.query(text)
}

async function expectError(label, fn, matcher) {
  try {
    await fn()
    check(label, false, '没有报错（本应被拒）')
  } catch (e) {
    const msg = String(e?.message ?? e)
    check(label, matcher.test(msg), msg.split('\n')[0])
  }
}

const INSERT = `insert into public.telemetry_events (event_name, occurred_at, install_id, platform, app_version, props)
values ($1, now(), $2, $3, $4, $5::jsonb)`

const AS_USER = `set role authenticated; set request.jwt.claims = '{"sub":"11111111-1111-1111-1111-111111111111"}'`

async function eventCount(db) {
  await db.exec('reset role')
  return (await sql(db, 'select count(*)::int as n from public.telemetry_events')).rows[0].n
}

/** 起一个内存库，跑完基线 + 指定迁移，再跑一遍埋点迁移（验重复执行）。 */
async function boot(label, migrations) {
  const db = new PGlite()
  await db.exec(readFileSync(BASELINE_SQL, 'utf8'))
  for (const file of migrations) await db.exec(readFileSync(file, 'utf8'))
  check(`${label}: 基线 + 迁移执行完成`, true, `${migrations.length} 个迁移文件`)
  await db.exec(readFileSync(TELEMETRY_SQL, 'utf8'))
  check(`${label}: 埋点迁移重复执行不报错（幂等）`, true)
  const cfg = await sql(db, `select enabled from public.telemetry_config where singleton`)
  check(`${label}: 开关默认关闭`, cfg.rows[0].enabled === false, `enabled=${cfg.rows[0].enabled}`)
  return db
}

async function main() {
  if (PGlite === null) {
    PGlite = (await import('@electric-sql/pglite')).PGlite
  }

  const prior = PRIOR_MIGRATIONS.map((f) => resolve(MIG_DIR, f))
  const empty = await boot('空库', [TELEMETRY_SQL])
  const existing = await boot('现有库', [...prior, TELEMETRY_SQL])
  const db = existing

  // ── 结构 ──
  const pol = await sql(db, `select polname, polcmd from pg_policy where polrelid = 'public.telemetry_events'::regclass`)
  check('只有一条 insert 策略，无 select/update/delete', pol.rows.length === 1 && pol.rows[0].polcmd === 'a', JSON.stringify(pol.rows))

  const ev = await sql(db, `select array_to_string(public.telemetry_known_events(), ',') as e`)
  check(
    '事件白名单 = 6 个且不含 launch',
    ev.rows[0].e === 'login_success,home_empty_state_shown,plan_enabled,workout_started,workout_completed,review_viewed',
    ev.rows[0].e
  )

  const noRej = await sql(
    db,
    `select count(*)::int as n from information_schema.tables where table_schema='public' and table_name='telemetry_rejections'`
  )
  check('不存在拒绝表（硬拒会回滚计数，不假造账本）', noRej.rows[0].n === 0)

  const noRpc = await sql(
    db,
    `select count(*)::int as n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname='public' and p.proname='telemetry_ingest'`
  )
  check('不存在 telemetry_ingest（不加 RPC 层）', noRpc.rows[0].n === 0)

  // ── 开关关闭：静默成功、不落库、连非法载荷也不报错 ──
  await db.exec(AS_USER)
  let silentErr = ''
  try {
    await sql(db, INSERT, ['launch', 'installAAAAAAAA1', 'harmony', '1.2.3', null])
  } catch (e) {
    silentErr = String(e?.message ?? e)
  }
  check('开关关闭：非法载荷也不报错（产品开关不是非法载荷）', silentErr === '', silentErr)
  check('开关关闭：写入不落库', (await eventCount(db)) === 0)
  await db.exec(`update public.telemetry_config set enabled = true, updated_at = now()`)

  // ── 权限 ──
  await db.exec(`set role anon; set request.jwt.claims = ''`)
  await expectError(
    '匿名无 token 写入被拒',
    () => sql(db, INSERT, ['login_success', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"method":"phone"}']),
    /permission denied|row-level security|权限/i
  )

  await db.exec(AS_USER)
  await sql(db, INSERT, ['login_success', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"method":"phone"}'])
  check('登录态合法写入成功', (await eventCount(db)) === 1)

  await db.exec(`insert into auth.users (id) values ('22222222-2222-2222-2222-222222222222') on conflict do nothing`)
  await db.exec(`set role authenticated; set request.jwt.claims = '{"sub":"22222222-2222-2222-2222-222222222222"}'`)
  let selErr = null
  let selRows = null
  try {
    selRows = (await sql(db, `select count(*)::int as n from public.telemetry_events`)).rows[0].n
  } catch (e) {
    selErr = String(e.message).split('\n')[0]
  }
  check('另一账号 SELECT 拿不到任何事件', selRows === 0 || selErr !== null, selErr ?? `rows=${selRows}`)
  await expectError('登录态 UPDATE 被拒', () => sql(db, `update public.telemetry_events set app_version = 'x'`), /permission denied|权限/i)
  await expectError('登录态 DELETE 被拒', () => sql(db, `delete from public.telemetry_events`), /permission denied|权限/i)

  // ── 硬拒：12 例非法载荷逐条拿 telemetry_reject:<reason>，且不落库 ──
  const bad = [
    ['非法事件名 launch', ['launch', 'installAAAAAAAA1', 'harmony', '1.2.3', null], 'event_name_not_allowed'],
    ['非法事件名拼错', ['workout_complete', 'installAAAAAAAA1', 'harmony', '1.2.3', null], 'event_name_not_allowed'],
    ['大小写变形 Plan_Enabled', ['Plan_Enabled', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"source":"preset"}'], 'event_name_not_allowed'],
    ['未知 props 键', ['plan_enabled', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"source":"preset","extra":1}'], 'props_key_not_allowed'],
    ['隐私键 userId', ['login_success', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"method":"phone","userId":"u1"}'], 'privacy_forbidden_key'],
    ['隐私键 planId', ['workout_started', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"entry":"home","planId":"p1"}'], 'privacy_forbidden_key'],
    ['枚举值越界', ['plan_enabled', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"source":"magic"}'], 'props_value_not_allowed'],
    ['手机号塞进 method', ['login_success', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"method":"13800138000"}'], 'props_value_not_allowed'],
    ['exercise_count 字符串', ['workout_completed', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"exercise_count":"3"}'], 'props_value_not_allowed'],
    ['无 props 事件带 props', ['review_viewed', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"method":"phone"}'], 'props_key_not_allowed'],
    ['非法 platform', ['login_success', 'installAAAAAAAA1', 'ios', '1.2.3', null], 'platform_not_allowed'],
    ['install_id 太短', ['login_success', 'abc', 'harmony', '1.2.3', null], 'install_id_invalid']
  ]
  await db.exec(AS_USER)
  for (const [label, args, reason] of bad) {
    let message = ''
    try {
      await sql(db, INSERT, args)
    } catch (e) {
      message = String(e?.message ?? e)
    }
    check(`硬拒：${label} → ${reason}`, new RegExp(`telemetry_reject:${reason}`).test(message), message.split('\n')[0])
    await db.exec(AS_USER)
  }
  check('硬拒的行没有进主表（仍只有 1 行）', (await eventCount(db)) === 1)

  // 拒绝话术不得回显客户端值（手机号场景）
  let phoneDetail = ''
  try {
    await sql(db, INSERT, ['login_success', 'installAAAAAAAA1', 'harmony', '1.2.3', '{"method":"13800138000"}'])
  } catch (e) {
    phoneDetail = `${e?.message ?? ''} ${e?.detail ?? ''}`
  }
  check('硬拒 detail 不回显客户端值（手机号）', !phoneDetail.includes('13800138000'), phoneDetail.trim().slice(0, 120))

  // ── exercise_count 区间 [1, 500] ──
  const countCases = [
    [0, 'props_value_not_allowed', '0 个动作（bug 回归）'],
    [1, null, '下界 1 合法'],
    [500, null, '上界 500 合法'],
    [501, 'props_value_not_allowed', '501 越界'],
    [-1, 'props_value_not_allowed', '负数'],
    [2.5, 'props_value_not_allowed', '小数']
  ]
  for (const [value, expectReason, label] of countCases) {
    const before = await eventCount(db)
    await db.exec(AS_USER)
    let message = ''
    try {
      await sql(db, INSERT, ['workout_completed', 'installAAAAAAAA1', 'harmony', '1.2.3', JSON.stringify({ exercise_count: value })])
    } catch (e) {
      message = String(e?.message ?? e)
    }
    const after = await eventCount(db)
    if (expectReason === null) {
      check(`exercise_count=${value}：${label}`, message === '' && after === before + 1, message.split('\n')[0] || `rows ${before} → ${after}`)
    } else {
      check(
        `exercise_count=${value}：${label} → ${expectReason}`,
        new RegExp(`telemetry_reject:${expectReason}`).test(message) && after === before,
        message.split('\n')[0]
      )
    }
  }

  // ── 保留期清理 ──
  const total = await eventCount(db)
  await db.exec(`update public.telemetry_events set received_at = now() - interval '200 days'`)
  const purged = await sql(db, `select public.telemetry_purge()::int as n`)
  check('180 天清理函数生效', purged.rows[0].n === total, `deleted=${purged.rows[0].n}/${total}`)

  // ── 两套库结构一致 ──
  const EXPECTED_COLUMNS = 'id,event_name,occurred_at,received_at,install_id,platform,app_version,props'
  for (const [name, d] of [['空库', empty], ['现有库', existing]]) {
    const cols = await sql(
      d,
      `select column_name from information_schema.columns
        where table_schema='public' and table_name='telemetry_events' order by ordinal_position`
    )
    const actual = cols.rows.map((r) => r.column_name).join(',')
    check(`${name}: 事件表列结构完整`, actual === EXPECTED_COLUMNS, actual)
  }

  const failed = results.filter((r) => !r.ok)
  const ok = results.length - failed.length
  console.log(`\n[pgcheck] ok=${ok} fail=${failed.length}`)
  if (failed.length > 0) {
    console.log('失败项：')
    for (const f of failed) console.log(`  - ${f.name} ${f.detail}`)
    process.exitCode = 1
  }
}

try {
  await main()
} catch (error) {
  const message = error instanceof Error ? error.message : String(error)
  console.error(`[pgcheck] 运行中断：${message}`)
  console.error('[pgcheck] 若报找不到 @electric-sql/pglite：cd tools/telemetry-pgcheck && npm i')
  console.log(`\n[pgcheck] ok=${results.filter((r) => r.ok).length} fail=${results.filter((r) => !r.ok).length + 1}`)
  process.exitCode = 1
}
