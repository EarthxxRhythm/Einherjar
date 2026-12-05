#!/usr/bin/env node
// 从迁移 SQL 导出埋点白名单：唯一真源 → 可供客户端做「发送前自校验」的一份文件。
//
// 为什么需要它：白名单本来只活在 SQL 里，两端各自抄一份就会漂（埋点最典型的失败是
// 一端少发一个事件、三个月后才发现漏斗少一段）。这里把 SQL 导出成
// contracts/telemetry-events.json，客户端直接吃这一份做本地校验与本地计数，
// 不需要再声明第二份事件名；生成物与 SQL 不一致时 CI 直接红。
//
// 用法：
//   node tools/export-telemetry-catalog.mjs          # 生成/覆盖 contracts/telemetry-events.json
//   node tools/export-telemetry-catalog.mjs --check  # 只比对，不一致退出 1（CI 用）

import { readFileSync, writeFileSync, existsSync } from 'node:fs'
import { resolve } from 'node:path'

import { parseServerTelemetry } from '../apps/harmony/tools/check-parity.mjs'

const repoRoot = resolve(import.meta.dirname, '..')
export const SQL_PATH = resolve(
  repoRoot,
  'server/supabase/migrations/20261205000000_telemetry_events.sql'
)
export const CATALOG_PATH = resolve(repoRoot, 'contracts/telemetry-events.json')

/** 整数型 props 的闭区间：`('event', 'key', array[min, max])`。 */
function parseBounds(sqlText) {
  const start = sqlText.indexOf('function public.telemetry_event_prop_bounds(')
  if (start < 0) throw new Error('迁移里找不到 telemetry_event_prop_bounds()')
  const end = sqlText.indexOf('$$;', start)
  const body = sqlText.slice(start, end)
  const bounds = new Map()
  for (const m of body.matchAll(/\('\s*([a-z_]+)'\s*,\s*'\s*([a-z_]+)'\s*,\s*array\[\s*(\d+)\s*,\s*(\d+)\s*\]\s*\)/g)) {
    bounds.set(`${m[1]}/${m[2]}`, [Number(m[3]), Number(m[4])])
  }
  return bounds
}

/**
 * 由迁移 SQL 生成目录对象。
 * @param {string} sqlText
 * @returns {{version:number, source:string, events:Array<{name:string, props:Array<object>}>}}
 */
export function buildCatalog(sqlText) {
  const events = parseServerTelemetry(sqlText)
  if (events === null || events.size === 0) {
    throw new Error('无法从迁移里解析出事件白名单（telemetry_known_events / _props_allowlist 结构变了？）')
  }
  const bounds = parseBounds(sqlText)

  const list = []
  for (const [name, props] of events) {
    const propList = []
    for (const [key, values] of props) {
      if (values.length > 0) {
        propList.push({ key, type: 'enum', values: [...values] })
        continue
      }
      const range = bounds.get(`${name}/${key}`)
      if (range === undefined) {
        throw new Error(`props 键「${name}.${key}」既没有枚举值也没有整数区间——白名单配置不完整`)
      }
      propList.push({ key, type: 'integer', min: range[0], max: range[1] })
    }
    list.push({ name, props: propList })
  }

  return {
    version: 1,
    source: 'server/supabase/migrations/20261205000000_telemetry_events.sql',
    events: list
  }
}

/** 稳定的序列化形式（2 空格缩进 + 末尾换行），保证生成物确定性。 */
export function serializeCatalog(catalog) {
  return `${JSON.stringify(catalog, null, 2)}\n`
}

export function readCatalogFromSql(sqlPath = SQL_PATH) {
  return serializeCatalog(buildCatalog(readFileSync(sqlPath, 'utf8')))
}

function main() {
  const checkOnly = process.argv.includes('--check')
  const expected = readCatalogFromSql()

  if (checkOnly) {
    const actual = existsSync(CATALOG_PATH) ? readFileSync(CATALOG_PATH, 'utf8') : ''
    if (actual !== expected) {
      console.error('[telemetry-catalog] contracts/telemetry-events.json 与迁移白名单不一致。')
      console.error('  修法：node tools/export-telemetry-catalog.mjs 重新生成并提交。')
      process.exit(1)
    }
    console.log('[telemetry-catalog] contracts/telemetry-events.json 与迁移白名单一致')
    return
  }

  writeFileSync(CATALOG_PATH, expected)
  const catalog = JSON.parse(expected)
  console.log(
    `[telemetry-catalog] 已生成 contracts/telemetry-events.json：` +
      `${catalog.events.length} 个事件、${catalog.events.reduce((n, e) => n + e.props.length, 0)} 个 props 键`
  )
}

const isDirectRun =
  process.argv[1] !== undefined && resolve(process.argv[1]) === resolve(import.meta.filename)

if (isDirectRun) {
  try {
    main()
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error))
    process.exit(1)
  }
}
