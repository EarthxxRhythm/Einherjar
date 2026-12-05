#!/usr/bin/env node
/**
 * check-kb.mjs —— 知识库自身的一致性门禁。
 *
 * 为什么需要：知识库的主体不是文章，而是**指针**（「这件事的真源在哪一份文件里」）。
 * 指针会以四种方式腐烂，而且都不报错：
 *   1. 被指向的文件改名/删除 —— 读者按指针找不到东西，只能自己猜；
 *   2. 状态列停在「现行」，而真源早已被取代 —— 按过期知识干活；
 *   3. 「最后核对」写成未来日期或从不更新 —— 时效标记变成装饰；
 *   4. 生成物被手改，或文档增删后没重新生成 —— 清单和磁盘分叉。
 * 本脚本把这四种腐烂变成红灯，与 `check-specs`（规范注册表）、`check-dead-refs`
 * （文档死链）、`check-glossary`（术语口径）互补：那三道管「规范写对没」，这道管
 * 「知识库指对了没」。
 *
 * 判据：
 *   KB-01 知识库四份手写文件 + 两份生成物必须存在
 *   KB-02 map.md 表头列顺序固定（机器按列解析，改名即静默失效）
 *   KB-03 map.md 每行：概念非空且唯一；类型/适用端/状态取受控值；最后核对是过去的
 *         YYYY-MM-DD；「会漂移」「失效信号」非空（这两列是知识库存在的理由，不许留空）
 *   KB-04 tasks.md：每行「我要做」唯一且非空，「跑什么」「哪道门禁会拦」非空
 *   KB-05 local-only.md：「本机缺失时」非空——本机专用知识在别人机器/CI 上必然不存在，
 *         没有降级说明就会把「看不见」误判成「不存在」
 *   KB-06 指针存在：三张表里反引号包裹的仓库内路径必须真实存在（复用 check-dead-refs
 *         的双基准解析：仓库根 + apps/harmony）
 *   KB-07 生成物同步：`_inventory.generated.md` / `llms.txt` 必须等于重新生成的结果
 *   KB-08 清单不含不入库路径（.gitignore 覆盖）：本地看得见、CI 看不见的地雷
 *   KB-09 孤儿（仅 --strict 拦）：docs 真源簇里没人指向、也没进注册表的文档
 *
 * 运行：node tools/check-kb.mjs [--strict] [--json]
 * 退出码：0 = 通过（可带警告）；1 = 存在红灯
 */

import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

import { isPastDate } from '../apps/harmony/tools/check-specs.mjs'
import { BASE_DIRS, collectFindings, findRepoRoot } from '../apps/harmony/tools/check-dead-refs.mjs'
import {
  buildInventory,
  buildLlms,
  collectEntries,
  INVENTORY_REL,
  LLMS_REL,
  loadIgnoreMatcher
} from './build-kb-index.mjs'
import { emitCountLine, isDirectRun as isDirectInvocation } from '../apps/harmony/tools/gate-cli.mjs'

const scriptDir = dirname(fileURLToPath(import.meta.url))
// 本文件位于 tools/：上溯一级即仓库根；定位失败（被复制到别处）时回退到位置推导。
export const repoRoot = findRepoRoot(scriptDir) ?? resolve(scriptDir, '..')

export const KB_REL = {
  readme: 'docs/knowledge/README.md',
  map: 'docs/knowledge/map.md',
  tasks: 'docs/knowledge/tasks.md',
  localOnly: 'docs/knowledge/local-only.md',
  inventory: INVENTORY_REL,
  llms: LLMS_REL
}

/** map.md 的列定义即解析契约：改列名 = 改脚本，必须同时改 `MAP_COLUMNS`。 */
export const MAP_COLUMNS = ['概念', '权威真源', '类型', '适用端', '状态', '最后核对', '会漂移', '失效信号']
export const TASK_COLUMNS = ['我要做', '先读（按顺序）', '跑什么', '哪道门禁会拦']
export const LOCAL_ONLY_COLUMNS = ['知识', '路径', '何时读', '为何不入库', '本机缺失时']

/** 受控取值：自造值会让「按状态过滤」失效，所以写错即红。 */
export const TYPE_ENUM = ['规范', '契约', '事实', '运维', '证据', '索引']
export const STATUS_ENUM = ['现行', '部分失效', '已被取代', '本机专用']
export const SIDE_ENUM = ['双端', '仅鸿蒙', '仅安卓', '不适用']

/**
 * 孤儿判定只看「真源簇」：这些簇里的文档必须有人指向。
 * 模板、证据、法务、原型、收尾快照不在此列——它们是留档，不是入口。
 */
export const ORPHAN_SCOPE_CLUSTERS = new Set([
  'docs-root',
  'docs/process',
  'docs/cloud',
  'docs/release',
  'docs/audit',
  'contracts',
  'conventions',
  'server'
])

/** 真源簇里天然不需要「被指向」的文件：它们自己就是入口或调度台。 */
export const ORPHAN_EXEMPT = new Set([
  'docs/knowledge/README.md',
  'docs/knowledge/map.md',
  'docs/knowledge/tasks.md',
  'docs/knowledge/local-only.md',
  'docs/README.md',
  'docs/glossary.md',
  'docs/spec-registry.md',
  'docs/CHANGELOG.md',
  'docs/blockers.md',
  'README.md',
  'CONTRIBUTING.md'
])

/** 按 `|` 切行，处理 `\|` 转义（单元格里可能出现竖线）。 */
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

/**
 * 解析一张固定列的表格：找到列名完全等于 expectedColumns 的表头，逐行收集。
 *
 * @param {string} text 文档全文
 * @param {string[]} expectedColumns 期望列名（顺序敏感）
 * @returns {{rows: Array<{cells: string[], line: number}>, error: string|null}}
 */
export function parseTable(text, expectedColumns) {
  const lines = text.split(/\r?\n/)
  let headerIndex = -1
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i].trim()
    if (!line.startsWith('|')) continue
    const cells = splitRow(line)
    if (cells.length === expectedColumns.length && cells.every((cell, idx) => cell === expectedColumns[idx])) {
      headerIndex = i
      break
    }
    // 同一张表但列名被改动：明确报「列被改」，比笼统的「找不到表」好排查
    if (cells.some((cell) => expectedColumns.includes(cell))) {
      return {
        rows: [],
        error: `表头列不匹配：期望 ${expectedColumns.join(' | ')}，实际 ${cells.join(' | ')}（第 ${i + 1} 行）`
      }
    }
  }
  if (headerIndex === -1) {
    return { rows: [], error: `找不到表头（期望列：${expectedColumns.join(' | ')}）` }
  }

  const rows = []
  for (let i = headerIndex + 1; i < lines.length; i += 1) {
    const raw = lines[i].trim()
    if (!raw.startsWith('|')) break
    const cells = splitRow(raw)
    if (cells.every((cell) => /^:?-+:?$/.test(cell))) continue
    if (cells.length !== expectedColumns.length) {
      return { rows: [], error: `第 ${i + 1} 行有 ${cells.length} 列，期望 ${expectedColumns.length} 列` }
    }
    rows.push({ cells, line: i + 1 })
  }
  if (rows.length === 0) return { rows: [], error: '表格没有数据行' }
  return { rows, error: null }
}

/**
 * 校验 map.md：受控取值 + 时效 + 必填列 + 概念唯一。
 *
 * @param {string} text map.md 全文
 * @param {Date} [today] 注入「今天」便于测试
 * @returns {string[]} findings
 */
export function validateMap(text, today = new Date()) {
  const { rows, error } = parseTable(text, MAP_COLUMNS)
  if (error !== null) return [`map.md：${error}`]

  const findings = []
  const seen = new Map()
  for (const row of rows) {
    const [concept, source, type, side, status, reviewed, drift, failure] = row.cells
    const where = `map.md 第 ${row.line} 行（${concept || '空概念'}）`

    if (concept === '') findings.push(`${where}：概念列为空`)
    if (concept !== '') {
      if (seen.has(concept)) findings.push(`${where}：概念重复（上一次在第 ${seen.get(concept)} 行）`)
      else seen.set(concept, row.line)
    }
    if (source === '') findings.push(`${where}：权威真源为空——没有真源就不是知识`)
    if (!TYPE_ENUM.includes(type)) findings.push(`${where}：类型「${type}」不在 ${TYPE_ENUM.join('/')} 内`)
    if (!SIDE_ENUM.includes(side)) findings.push(`${where}：适用端「${side}」不在 ${SIDE_ENUM.join('/')} 内`)
    if (!STATUS_ENUM.includes(status)) findings.push(`${where}：状态「${status}」不在 ${STATUS_ENUM.join('/')} 内`)
    if (!isPastDate(reviewed, today)) findings.push(`${where}：最后核对「${reviewed}」不是不晚于今天的 YYYY-MM-DD 日期`)
    if (drift === '') findings.push(`${where}：会漂移列为空——写清什么变化会让这条失真`)
    if (failure === '') findings.push(`${where}：失效信号列为空——写清什么现象出现即说明这条已过期`)
  }
  return findings
}

/** 校验 tasks.md：任务唯一、每条都要有可执行动作与拦截点。 */
export function validateTasks(text) {
  const { rows, error } = parseTable(text, TASK_COLUMNS)
  if (error !== null) return [`tasks.md：${error}`]

  const findings = []
  const seen = new Map()
  for (const row of rows) {
    const [task, read, run, gate] = row.cells
    const where = `tasks.md 第 ${row.line} 行（${task || '空任务'}）`
    if (task === '') findings.push(`${where}：「我要做」为空`)
    if (task !== '') {
      if (seen.has(task)) findings.push(`${where}：任务重复（上一次在第 ${seen.get(task)} 行）`)
      else seen.set(task, row.line)
    }
    if (read === '') findings.push(`${where}：先读列为空`)
    if (run === '') findings.push(`${where}：跑什么列为空`)
    if (gate === '') findings.push(`${where}：门禁列为空——没有拦截点的任务等于没人守`)
  }
  return findings
}

/** 校验 local-only.md：路径必须有降级说明（在 CI / 别人机器上必然缺失）。 */
export function validateLocalOnly(text) {
  const { rows, error } = parseTable(text, LOCAL_ONLY_COLUMNS)
  if (error !== null) return [`local-only.md：${error}`]

  const findings = []
  for (const row of rows) {
    const [name, path, when, why, absent] = row.cells
    const where = `local-only.md 第 ${row.line} 行（${name || '空条目'}）`
    if (name === '') findings.push(`${where}：知识列为空`)
    if (path === '') findings.push(`${where}：路径列为空`)
    if (when === '') findings.push(`${where}：何时读列为空`)
    if (why === '') findings.push(`${where}：为何不入库列为空`)
    if (absent === '') findings.push(`${where}：本机缺失时列为空——请写清缺失时改读什么/如何取证`)
  }
  return findings
}

/**
 * 收集「被指向」的路径集合：知识库四份文档 + 文档入口 + 注册表 + 契约。
 * 只认反引号包裹、且看起来像仓库内路径的字符串（与 check-dead-refs 同口径）。
 */
export function collectReferencedPaths(texts) {
  const refs = new Set()
  for (const text of texts) {
    for (const match of String(text).matchAll(/`([^`\n]+)`/g)) {
      const candidate = match[1].trim().replace(/[:#]\d+(?:-\d+)?$/, '')
      if (!/^(apps|entry|tools|design|docs|tasks|openspec|content|AppScope|hvigor|server|contracts|web|site|remix|remotion)\//.test(candidate)) continue
      if (!/\.(md|ets|ts|js|mjs|json|json5|py|ps1|sh|bat|html|yaml|yml|txt|sql)$/i.test(candidate)) continue
      refs.add(candidate)
    }
  }
  return refs
}

/**
 * 孤儿判定：真源簇里既未被任何入口指向、也未登记的文档。
 *
 * @param {Array<{path: string, cluster: string}>} entries 全部知识载体
 * @param {Set<string>} referenced 被指向的路径
 * @returns {string[]} 孤儿路径
 */
export function findOrphans(entries, referenced) {
  return entries
    .filter((entry) => ORPHAN_SCOPE_CLUSTERS.has(entry.cluster))
    .filter((entry) => !ORPHAN_EXEMPT.has(entry.path))
    .filter((entry) => !referenced.has(entry.path))
    .map((entry) => entry.path)
}

/** 读文件，缺失返回 null。 */
function readIfExists(rootDir, rel) {
  const abs = join(rootDir, rel)
  return existsSync(abs) ? readFileSync(abs, 'utf8') : null
}

/**
 * 核心校验（纯函数，便于单测注入临时目录）。
 *
 * @param {object} options
 * @param {string} options.rootDir 仓库根
 * @param {Date} [options.today]
 * @param {boolean} [options.strict] 孤儿是否算红灯
 * @param {string[]} [options.baseDirs] 路径断言的解析基准（单测注入临时目录）
 * @returns {{findings: string[], warnings: string[], stats: object}}
 */
export function checkKnowledgeBase({ rootDir = repoRoot, today = new Date(), strict = false, baseDirs = BASE_DIRS } = {}) {
  const findings = []
  const warnings = []

  // KB-01 文件存在
  for (const rel of Object.values(KB_REL)) {
    if (!existsSync(join(rootDir, rel))) findings.push(`KB-01 缺少知识库文件：${rel}`)
  }
  if (findings.length > 0 && !existsSync(join(rootDir, KB_REL.map))) {
    // 缺少主表时后续校验全是噪声，直接返回
    return { findings, warnings, stats: { entries: 0 } }
  }

  const mapText = readIfExists(rootDir, KB_REL.map) ?? ''
  const tasksText = readIfExists(rootDir, KB_REL.tasks) ?? ''
  const localText = readIfExists(rootDir, KB_REL.localOnly) ?? ''

  // KB-02/03、KB-04、KB-05
  findings.push(...validateMap(mapText, today))
  findings.push(...validateTasks(tasksText))
  findings.push(...validateLocalOnly(localText))

  // KB-06 指针存在
  const pointerTargets = [KB_REL.readme, KB_REL.map, KB_REL.tasks, KB_REL.localOnly]
    .map((rel) => join(rootDir, rel))
    .filter((abs) => existsSync(abs))
  const { findings: deadRefs, checked } = collectFindings(pointerTargets, baseDirs, rootDir)
  for (const item of deadRefs) {
    findings.push(`KB-06 指针指向不存在的路径：${item.file}:${item.line} -> ${item.ref}`)
  }

  // KB-07 生成物同步
  const entries = collectEntries(rootDir)
  const expectedInventory = buildInventory(entries)
  const expectedLlms = buildLlms(entries)
  const actualInventory = readIfExists(rootDir, KB_REL.inventory)
  const actualLlms = readIfExists(rootDir, KB_REL.llms)
  if (actualInventory !== expectedInventory) {
    findings.push(`KB-07 ${KB_REL.inventory} 与重新生成的结果不一致（手改，或文档增删后未重新生成）`)
  }
  if (actualLlms !== expectedLlms) {
    findings.push(`KB-07 ${KB_REL.llms} 与重新生成的结果不一致（手改，或文档增删后未重新生成）`)
  }

  // KB-08 清单不含不入库路径：本地能看见、别人的机器与 CI 看不见
  const isIgnored = loadIgnoreMatcher(rootDir)
  if (actualInventory !== null) {
    for (const match of actualInventory.matchAll(/^\| `([^`]+)` \|/gm)) {
      const rel = match[1]
      if (isIgnored(rel)) findings.push(`KB-08 清单收录了不入库的路径：${rel}（.gitignore 覆盖，CI 上必然不存在）`)
      else if (!existsSync(join(rootDir, rel))) findings.push(`KB-08 清单指向不存在的文件：${rel}`)
    }
  }

  // KB-09 孤儿
  const referenced = collectReferencedPaths([
    mapText,
    tasksText,
    localText,
    readIfExists(rootDir, KB_REL.readme) ?? '',
    readIfExists(rootDir, 'docs/README.md') ?? '',
    readIfExists(rootDir, 'docs/spec-registry.md') ?? '',
    readIfExists(rootDir, 'contracts/README.md') ?? ''
  ])
  const orphans = findOrphans(entries, referenced)
  if (orphans.length > 0) {
    const list = orphans.map((rel) => `  - ${rel}`).join('\n')
    if (strict) findings.push(`KB-09 ${orphans.length} 份真源簇文档没有任何入口指向：\n${list}`)
    else warnings.push(`KB-09 ${orphans.length} 份真源簇文档没有任何入口指向（--strict 可拦）：\n${list}`)
  }

  return {
    findings,
    warnings,
    stats: { entries: entries.length, pointers: checked, orphans: orphans.length }
  }
}

function main() {
  const strict = process.argv.includes('--strict')
  const asJson = process.argv.includes('--json')
  const { findings, warnings, stats } = checkKnowledgeBase({ rootDir: repoRoot, strict })

  if (asJson) {
    console.log(JSON.stringify({ repoRoot, stats, findings, warnings }, null, 2))
  } else {
    for (const warning of warnings) console.warn(`[kb] 警告 ${warning}`)
    if (findings.length === 0) {
      console.log(`[kb] 知识库一致：${stats.entries} 份文档、${stats.pointers} 条指针、${stats.orphans} 份未指向`)
    } else {
      console.error(`[kb] ${findings.length} 处不一致：`)
      for (const finding of findings) console.error(`  - ${finding}`)
      console.error('修法：指针失效就改路径；状态过期就改状态并在「失效信号」写清判据；')
      console.error('      生成物不一致就跑 node tools/build-kb-index.mjs（勿手改）；孤儿补进 map.md 或 docs/README.md。')
    }
  }

  // 计数行先于 exit（exit 之后什么都打不出来）。
  const kbStats = typeof stats === 'object' && stats !== null ? stats : { entries: 0 }
  emitCountLine('kb', Number(kbStats.entries) || 0, findings.length)
  process.exit(findings.length === 0 ? 0 : 1)
}

// 判据对两侧都取 realpath（见 gate-cli.mjs）：只比字符串时经联结/subst 会判 false，
// main() 不跑 → 零字节输出 + exit 0（假绿）。
const isDirectRun = isDirectInvocation(import.meta.url)

if (isDirectRun) {
  main()
}

// 供单测断言「本脚本确实在相对仓库根解析」，避免 cwd 漂移导致静默失效
export const repoRootRelative = relative(process.cwd(), repoRoot)
