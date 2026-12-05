#!/usr/bin/env node
/**
 * build-kb-index.mjs —— 生成知识库的「全量清单」与「机器入口」。
 *
 * 为什么需要它：docs/ 下已有几十份 Markdown，靠人手维护一份「有哪些文档」的清单必然漂移
 * ——新增文档没人登记、删除文档留下死行、状态改了清单不改。这里把「清单」变成生成物：
 * 扫描磁盘 + 解析每份文档的 6 行统一头部，输出两个文件：
 *
 *   docs/knowledge/_inventory.generated.md   全量清单（人看：有哪些、什么状态、最后核对何时）
 *   docs/knowledge/llms.txt                  机器入口（会话看：按簇列路径 + 标题，先读哪个）
 *
 * 与既有体系的分工：
 *   - `docs/spec-registry.md` 管「规范的层级与强制方式」——是裁定，不是清单。
 *   - 本文件管「仓库里到底有哪些知识载体」——是清单，不做任何裁定。
 *   - 状态/层级/最后核对一律从文档自己的头部读，不在这里二次判断，避免两处口径打架。
 *
 * 生成物是确定性的（按路径排序、不含时间戳），所以可以入库；手改会被
 * `tools/check-kb.mjs` 的同步检查判红。
 *
 * 用法：
 *   node tools/build-kb-index.mjs           生成/更新两个生成物
 *   node tools/build-kb-index.mjs --check   只比对不写，不一致退出码 1（门禁用这个）
 */

import { execSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

// 头部解析与日期判定直接复用规范注册表的实现：两份文档的头部是同一套格式，
// 各自实现一份必然在「缺字段」「未来日期」这些边界上分叉。
import { HEADER_FIELDS, parseHeader } from '../apps/harmony/tools/check-specs.mjs'

const scriptDir = dirname(fileURLToPath(import.meta.url))
export const repoRoot = resolve(scriptDir, '..')

export const INVENTORY_REL = 'docs/knowledge/_inventory.generated.md'
export const LLMS_REL = 'docs/knowledge/llms.txt'

/** docs/ 下这些子目录不进清单：历史归档、非文档资产。 */
const DOC_SKIP_TOP_DIRS = new Set(['archive', 'superpowers', 'skills', 'screenshots', 'diagrams'])

/**
 * 读 `.gitignore` 并做最小匹配：清单只能列**入库**的文档，否则在 CI 与别人的机器上
 * 每条都是死引用。这里不实现完整 gitignore 语义，只覆盖本仓库用到的三种写法：
 * `/dir/`（前缀）、`/path/file.md`（精确）、`/path/*.md`（单段通配）。
 * 覆盖不到的写法由 `check-kb` 交叉判定：清单里出现 git 未跟踪的路径即红。
 */
export function loadIgnoreMatcher(rootDir) {
  const abs = join(rootDir, '.gitignore')
  if (!existsSync(abs)) return () => false
  const patterns = readFileSync(abs, 'utf8')
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line !== '' && !line.startsWith('#'))
    .map((line) => (line.startsWith('/') ? line.slice(1) : line))
    .filter((line) => !line.startsWith('!'))

  return (relPath) => {
    for (const pattern of patterns) {
      if (pattern.endsWith('/')) {
        if (relPath.startsWith(pattern)) return true
        continue
      }
      if (pattern.includes('*')) {
        const re = new RegExp(`^${pattern.split('*').map((part) => part.replace(/[.+^${}()|[\]\\]/g, '\\$&')).join('[^/]*')}$`)
        if (re.test(relPath)) return true
        continue
      }
      if (relPath === pattern) return true
    }
    return false
  }
}

/**
 * docs/ 之外的知识载体——全部显式列举。
 * 不做全仓递归：`node_modules/`、`build/`、`oh_modules/` 里也有 README，那不属于本项目的知识。
 */
const EXTRA_FILES = [
  'README.md',
  'CONTRIBUTING.md',
  'contracts/README.md',
  'server/deploy/README.md',
  'apps/android/CONVENTIONS.md',
  'apps/harmony/entry/src/main/ets/common/services/CONVENTIONS.md',
  'apps/harmony/entry/src/main/ets/shared/CONVENTIONS.md',
  'apps/harmony/entry/src/main/ets/components/CONVENTIONS.md',
  'apps/harmony/entry/src/main/ets/features/workout/pages/CONVENTIONS.md',
  'apps/harmony/entry/src/main/ets/features/workout/services/CONVENTIONS.md',
  'web/README.md',
  'site/README.md',
  'apps/android/app/libs/README.md',
  'apps/harmony/tools/visual-diff/README.md',
  // 取证图（交互版）：README 里对外引用的五张图，链进去保证「证据也可检」
  'docs/diagrams/01-architecture.html',
  'docs/diagrams/02-cloud-sync.html',
  'docs/diagrams/03-content-pipeline.html',
  'docs/diagrams/04-quality-gates.html',
  'docs/diagrams/05-workout-session.html'
]

/** 取证图没有 Markdown 标题，标题取固定表（改名即失配，自会被清单暴露）。 */
const DIAGRAM_TITLES = {
  'docs/diagrams/01-architecture.html': '系统构成',
  'docs/diagrams/02-cloud-sync.html': '登录与云同步',
  'docs/diagrams/03-content-pipeline.html': '内容管线',
  'docs/diagrams/04-quality-gates.html': '质量门禁',
  'docs/diagrams/05-workout-session.html': '训练会话生命周期'
}

/** 簇的顺序即清单与机器入口的分节顺序：先读的放前面。 */
const CLUSTER_ORDER = [
  ['docs-root', 'docs 根级'],
  ['docs/knowledge', '知识库'],
  ['docs/diagrams', '取证图（交互版，HTML）'],
  ['docs/process', '工程流程与规范'],
  ['docs/cloud', '云与数据'],
  ['docs/release', '构建与发布'],
  ['docs/audit', '模块审计基线'],
  ['contracts', '跨端契约'],
  ['conventions', '代码就近约束（进目录改代码前必读）'],
  ['server', '后端与运维'],
  ['docs/ui', 'UI 与视觉验收'],
  ['docs/prototype', '原型还原'],
  ['docs/architecture', '架构图集'],
  ['docs/security', '凭据与安全'],
  ['docs/closeout', '阶段收尾（历史快照）'],
  ['docs/legal', '法务'],
  ['root', '仓库根'],
  ['subproject', '子工程 README']
]

/** 已知的 docs/ 子目录 → 簇；未列出的新目录会归到 docs 根级并在清单里显形（提醒补映射）。 */
const DOC_TOP_DIR_CLUSTERS = {
  knowledge: 'docs/knowledge',
  diagrams: 'docs/diagrams',
  process: 'docs/process',
  cloud: 'docs/cloud',
  release: 'docs/release',
  audit: 'docs/audit',
  ui: 'docs/ui',
  prototype: 'docs/prototype',
  architecture: 'docs/architecture',
  security: 'docs/security',
  closeout: 'docs/closeout',
  legal: 'docs/legal'
}

/**
 * 判断一份文档属于哪个簇。入参是相对仓库根的正斜杠路径。
 *
 * @param {string} relPath 如 `docs/process/dual-platform-parity.md`
 * @returns {string} 簇 id（见 CLUSTER_ORDER）
 */
export function clusterOf(relPath) {
  if (!relPath.startsWith('docs/')) {
    if (relPath.startsWith('contracts/')) return 'contracts'
    if (relPath.endsWith('CONVENTIONS.md')) return 'conventions'
    if (relPath.startsWith('server/')) return 'server'
    if (relPath === 'README.md' || relPath === 'CONTRIBUTING.md') return 'root'
    return 'subproject'
  }
  const rest = relPath.slice('docs/'.length)
  const slash = rest.indexOf('/')
  if (slash === -1) return 'docs-root'
  const top = rest.slice(0, slash)
  return DOC_TOP_DIR_CLUSTERS[top] ?? 'docs-root'
}

/**
 * 已入库（git tracked）的文件集合，相对仓库根、正斜杠。
 *
 * 为什么需要：生成器原先扫的是**工作区**，于是别人未跟踪、未提交的文档也会被收进清单——
 * 提交后干净检出重新生成必然对不上（KB-07 红）。让工具对“工作区里有什么”免疫，
 * 比让人记住“别把未跟踪文档带进去”可靠。
 *
 * git 不可用（如单测临时目录）时返回 null，调用方回退到全量扫描。
 */
function listTrackedFiles(rootDir) {
  try {
    const out = execSync('git ls-files -z docs', { cwd: rootDir, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 })
    const set = new Set(out.split('\u0000').filter(Boolean).map((p) => p.replace(/\\/g, '/')))
    return set.size > 0 ? set : null
  } catch {
    return null
  }
}

/** 递归收集 docs/ 下的 Markdown，跳过不入库与纯资产目录。只收已入库文件（见 listTrackedFiles）。 */
export function collectDocFiles(rootDir) {
  const tracked = listTrackedFiles(rootDir)
  const out = []
  const walk = (dir, depth) => {
    let entries
    try {
      entries = readdirSync(dir, { withFileTypes: true })
    } catch {
      return
    }
    for (const entry of entries) {
      const full = join(dir, entry.name)
      if (entry.isDirectory()) {
        if (depth === 0 && DOC_SKIP_TOP_DIRS.has(entry.name)) continue
        if (entry.name === 'node_modules') continue
        walk(full, depth + 1)
        continue
      }
      if (!entry.isFile() || !/\.md$/i.test(entry.name)) continue
      const relPath = relative(rootDir, full).replace(/\\/g, '/')
      // 工作区里存在但未入库的文档不进清单：它们还不是项目的一部分（CI/干净检出看不到）。
      if (tracked !== null && !tracked.has(relPath)) continue
      out.push(relPath)
    }
  }
  walk(join(rootDir, 'docs'), 0)
  return out.sort()
}

/**
 * 汇总全部知识载体：路径 + 头部字段。
 *
 * @param {string} rootDir 仓库根
 * @param {(relPath: string) => string} [readText] 读文件，便于单测注入
 */
export function collectEntries(rootDir = repoRoot, readText) {
  const read = readText ?? ((rel) => readFileSync(join(rootDir, rel), 'utf8'))
  const isIgnored = loadIgnoreMatcher(rootDir)
  const candidates = [...collectDocFiles(rootDir), ...EXTRA_FILES]
    .filter((rel) => existsSync(join(rootDir, rel)))
    // 生成物自身不入清单：否则「生成后重新生成」会让内容翻倍漂移，--check 永远对不上。
    .filter((rel) => rel !== INVENTORY_REL)
    // 不入库的本地文档（.gitignore 覆盖）一律排除——本地看得见、CI 看不见的文档不能进清单。
    .filter((rel) => !isIgnored(rel))
    .sort()

  return candidates.map((rel) => {
    const text = read(rel)
    const { found, missing, h1 } = parseHeader(text)
    return {
      path: rel,
      cluster: clusterOf(rel),
      title: h1 === null ? DIAGRAM_TITLES[rel] ?? null : h1.replace(/^#\s+/, '').trim(),
      level: found['层级'] ?? null,
      status: found['状态'] ?? null,
      reviewed: found['最后核对'] ?? null,
      missingHeader: missing
    }
  })
}

function cell(value) {
  if (value === null || value === undefined || value === '') return '—'
  return String(value).replace(/\|/g, '\\|').trim()
}

/** 按簇分组，保持 CLUSTER_ORDER 的顺序，空簇不输出。 */
function groupByCluster(entries) {
  const groups = []
  for (const [id, label] of CLUSTER_ORDER) {
    const members = entries.filter((entry) => entry.cluster === id)
    if (members.length > 0) groups.push({ id, label, members })
  }
  return groups
}

/**
 * 渲染全量清单。
 * 表里只放路径与状态，**不放标题**：标题里可能含历史口径词，清单一旦被登记进
 * 规范注册表就会进 `check-glossary.mjs` 的「现行」扫描范围，标题会把口径闸门变成噪声源。
 */
export function buildInventory(entries) {
  const groups = groupByCluster(entries)
  const withHeader = entries.filter((entry) => entry.missingHeader.length === 0).length
  const lines = [
    '# 知识库清单（生成物）',
    '',
    '> 本文件由 `tools/build-kb-index.mjs` 生成，**不要手改**。',
    '> 手改会被 `node tools/check-kb.mjs` 判红；重新生成：`node tools/build-kb-index.mjs`。',
    `> 共 ${entries.length} 份文档：${withHeader} 份带 6 行统一头部，${entries.length - withHeader} 份不带（模板、证据、子工程 README 不强制）。`,
    '> 头部字段：' + HEADER_FIELDS.join(' / ') + '。缺头部不等于文档无效，只说明它不属于「规范」类。',
    ''
  ]

  for (const group of groups) {
    lines.push(`## ${group.label}（${group.members.length}）`, '')
    lines.push('| 文件 | 层级 | 状态 | 最后核对 |')
    lines.push('|---|---|---|---|')
    for (const entry of group.members) {
      lines.push(
        `| \`${entry.path}\` | ${cell(entry.level)} | ${cell(entry.status)} | ${cell(entry.reviewed)} |`
      )
    }
    lines.push('')
  }

  return `${lines.join('\n').trimEnd()}\n`
}

/**
 * 渲染机器入口（llms.txt）。
 * 给会话用：先按簇看有哪些文件，再决定读哪一份——避免「全量塞进上下文」。
 * 标题在这里保留：`.txt` 不进术语闸门，标题是检索时最有效的关键词。
 */
export function buildLlms(entries) {
  const groups = groupByCluster(entries)
  const lines = [
    '# FitTracker 知识库',
    '',
    '> 双端健身训练记录应用：HarmonyOS（ArkTS / ArkUI）+ Android（Kotlin / Compose）各自原生实现，',
    '> 共用 `contracts/` 跨端数据契约，登录后整包快照自动同步到自托管 Supabase。',
    '> 本文件由 `tools/build-kb-index.mjs` 生成，是给 agent 的机器入口——不要通读全部文档。',
    '',
    '## 检索顺序',
    '',
    '1. `docs/knowledge/map.md` —— 概念 → 权威真源（含状态、会漂移、失效信号）',
    '2. `docs/knowledge/tasks.md` —— 我要做 X → 先读什么、跑什么、哪道门禁会拦',
    '3. `docs/knowledge/local-only.md` —— 不入库的本机知识（会话踩坑、设计资料）',
    '4. `docs/spec-registry.md` —— 规范的层级与强制执行方式（L1 / L2 / L3）',
    '5. `docs/glossary.md` —— 术语与口径的唯一真源',
    ''
  ]

  for (const group of groups) {
    lines.push(`## ${group.label}`, '')
    for (const entry of group.members) {
      const title = entry.title === null ? '' : ` — ${entry.title}`
      lines.push(`- ${entry.path}${title}`)
    }
    lines.push('')
  }

  lines.push(
    '## 门禁与自检',
    '',
    '- `cd apps/harmony && node tools/check-gates.mjs` —— 总门禁（内容构建 → 页面注册 → 空白 → 死链 → web CSS 变量 → 规范注册表 → 术语口径 → 知识库 → 双端对等 → 代码规则 → 内容 gif 回归 → ArkTS 编译）',
    '- `cd apps/harmony && node tools/check-gates.mjs --skip-build` —— 跳过编译段；仅限明确不含 `apps/harmony/**/*.ets` 的改动',
    '- `node tools/check-kb.mjs` —— 知识库自身的一致性（指针存在、状态枚举、时效、生成物同步）',
    '- `node tools/build-kb-index.mjs` —— 重新生成本文件与 `_inventory.generated.md`',
    '- `node tools/run-tests.mjs` —— 根级全部单测',
    ''
  )

  return `${lines.join('\n').trimEnd()}\n`
}

/** 把生成结果与磁盘现状比对，返回不一致的文件清单（空数组即同步）。 */
export function compareGenerated(entries, rootDir = repoRoot) {
  const expected = new Map([
    [INVENTORY_REL, buildInventory(entries)],
    [LLMS_REL, buildLlms(entries)]
  ])
  const drifted = []
  for (const [rel, text] of expected) {
    const abs = join(rootDir, rel)
    const actual = existsSync(abs) ? readFileSync(abs, 'utf8') : null
    if (actual !== text) drifted.push(rel)
  }
  return drifted
}

function main() {
  const checkOnly = process.argv.includes('--check')
  const entries = collectEntries(repoRoot)

  if (checkOnly) {
    const drifted = compareGenerated(entries, repoRoot)
    if (drifted.length > 0) {
      console.error('[kb-index] 生成物与磁盘不一致（被手改，或有文档新增/删除后没重新生成）：')
      for (const rel of drifted) console.error(`  - ${rel}`)
      console.error('修法：node tools/build-kb-index.mjs，然后 review 差异。')
      process.exit(1)
    }
    console.log(`[kb-index] 清单与机器入口已同步（${entries.length} 份文档）`)
    return
  }

  mkdirSync(join(repoRoot, 'docs/knowledge'), { recursive: true })
  writeFileSync(join(repoRoot, INVENTORY_REL), buildInventory(entries), 'utf8')
  writeFileSync(join(repoRoot, LLMS_REL), buildLlms(entries), 'utf8')
  console.log(`[kb-index] 已生成 ${INVENTORY_REL} 与 ${LLMS_REL}（${entries.length} 份文档）`)
}

const isDirectRun =
  process.argv[1] !== undefined && resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url))

if (isDirectRun) {
  try {
    main()
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error))
    process.exit(1)
  }
}
