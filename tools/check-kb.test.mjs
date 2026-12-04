// check-kb.mjs 的回归测试。
//
// 背景：知识库是「指针表」，它的失效方式全是静默的——路径改名、状态过期、
// 生成物被手改，页面照样渲染，读者照样照做。所以这里逐条守住判据，重点覆盖
// 三类历史教训：
//   1. **列名被改**：脚本按列位置解析，改列名等于整张表静默失效（KB-02）；
//   2. **未来日期**：`最后核对` 写成未来会让人以为刚核对过（KB-03）；
//   3. **本机路径**：`local-only.md` 里的路径在 CI 上必然不存在，降级说明不能空（KB-05）。
//
// 全程只碰临时目录，不读真实仓库内容、不触网络。
//
// 运行：node --test tools/check-kb.test.mjs

import { test } from 'node:test'
import assert from 'node:assert/strict'

import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

import {
  LOCAL_ONLY_COLUMNS,
  MAP_COLUMNS,
  TASK_COLUMNS,
  checkKnowledgeBase,
  collectReferencedPaths,
  findOrphans,
  parseTable,
  validateLocalOnly,
  validateMap,
  validateTasks
} from './check-kb.mjs'
import { buildInventory, buildLlms, collectEntries } from './build-kb-index.mjs'

const TODAY = new Date('2026-12-05T12:00:00Z')

// ── fixture ────────────────────────────────────────────────────────

function mapTable(rows) {
  const head = `| ${MAP_COLUMNS.join(' | ')} |`
  const sep = `|${MAP_COLUMNS.map(() => '---').join('|')}|`
  return ['# 概念表', '', head, sep, ...rows.map((cells) => `| ${cells.join(' | ')} |`)].join('\n')
}

function goodMapRow(overrides = {}) {
  const base = ['概念甲', '`docs/knowledge/map.md`', '规范', '双端', '现行', '2026-12-01', '代码改名', '出现新真源']
  const merged = base.map((value, index) => (overrides[index] === undefined ? value : overrides[index]))
  return merged
}

// ── parseTable：列契约 ─────────────────────────────────────────────

test('parseTable 按列名精确匹配并跳过分隔行', () => {
  const text = mapTable([goodMapRow()])
  const { rows, error } = parseTable(text, MAP_COLUMNS)
  assert.equal(error, null)
  assert.equal(rows.length, 1)
  assert.equal(rows[0].cells[0], '概念甲')
})

test('parseTable 在列名被改动时报「列不匹配」而不是笼统的「找不到表」', () => {
  const text = mapTable([goodMapRow()]).replace('| 失效信号 |', '| 过期信号 |')
  const { rows, error } = parseTable(text, MAP_COLUMNS)
  assert.deepEqual(rows, [])
  assert.match(String(error), /表头列不匹配/)
})

test('parseTable 在数据行列数不符时报行号', () => {
  const text = mapTable([goodMapRow()]).replace('| 出现新真源 |', '| 出现新真源 | 多余 |')
  const { error } = parseTable(text, MAP_COLUMNS)
  assert.match(String(error), /第 5 行/)
})

// ── validateMap：受控取值与时效 ────────────────────────────────────

test('validateMap 对合规表返回空 findings', () => {
  assert.deepEqual(validateMap(mapTable([goodMapRow()]), TODAY), [])
})

test('validateMap 拦住重复概念、越界枚举与未来日期', () => {
  const text = mapTable([
    goodMapRow(),
    goodMapRow(), // 概念重复
    goodMapRow({ 0: '概念乙', 2: '猜测', 3: '双端端', 4: '大概现行', 5: '2099-01-01' })
  ])
  const findings = validateMap(text, TODAY).join('\n')
  assert.match(findings, /概念重复/)
  assert.match(findings, /类型「猜测」/)
  assert.match(findings, /适用端「双端端」/)
  assert.match(findings, /状态「大概现行」/)
  assert.match(findings, /不是不晚于今天的 YYYY-MM-DD/)
})

test('validateMap 拦住「会漂移」「失效信号」留空——这两列是知识库存在的理由', () => {
  const findings = validateMap(mapTable([goodMapRow({ 6: '', 7: '' })]), TODAY).join('\n')
  assert.match(findings, /会漂移列为空/)
  assert.match(findings, /失效信号列为空/)
})

// ── validateTasks / validateLocalOnly ──────────────────────────────

function simpleTable(columns, cells) {
  const head = `| ${columns.join(' | ')} |`
  const sep = `|${columns.map(() => '---').join('|')}|`
  return ['# 表', '', head, sep, `| ${cells.join(' | ')} |`].join('\n')
}

test('validateTasks 要求每条任务都有可执行动作与拦截点', () => {
  const empty = simpleTable(TASK_COLUMNS, ['改契约', '读契约', '', ''])
  const findings = validateTasks(empty).join('\n')
  assert.match(findings, /跑什么列为空/)
  assert.match(findings, /门禁列为空/)
})

test('validateLocalOnly 要求写清本机缺失时的替代路径', () => {
  const empty = simpleTable(LOCAL_ONLY_COLUMNS, ['踩坑台账', '.rivet/HANDOFF.md', '动手前', '含真实地址', ''])
  const findings = validateLocalOnly(empty).join('\n')
  assert.match(findings, /本机缺失时列为空/)
})

// ── 孤儿判定 ──────────────────────────────────────────────────────

test('findOrphans 只看真源簇，并放过入口类文件', () => {
  const entries = [
    { path: 'docs/process/a.md', cluster: 'docs/process' },
    { path: 'docs/ui/template.md', cluster: 'docs/ui' },
    { path: 'docs/README.md', cluster: 'docs-root' },
    { path: 'contracts/README.md', cluster: 'contracts' }
  ]
  const orphans = findOrphans(entries, new Set(['contracts/README.md']))
  assert.deepEqual(orphans, ['docs/process/a.md'])
})

test('collectReferencedPaths 只收仓库内路径形态的字符串', () => {
  const refs = collectReferencedPaths(['读 `docs/process/a.md` 与 `node tools/x.mjs` 以及 `AGENTS.md`'])
  assert.ok(refs.has('docs/process/a.md'))
  assert.ok(!refs.has('node tools/x.mjs'))
  assert.ok(!refs.has('AGENTS.md'))
})

// ── 生成物确定性 ──────────────────────────────────────────────────

test('buildInventory / buildLlms 对同一输入输出稳定，且清单不含标题', () => {
  const entries = [
    {
      path: 'docs/process/a.md',
      cluster: 'docs/process',
      title: '甲文档',
      level: 'L2 展开',
      status: '现行',
      reviewed: '2026-12-01',
      missingHeader: []
    },
    {
      path: 'docs/ui/b.md',
      cluster: 'docs/ui',
      title: '乙文档',
      level: null,
      status: null,
      reviewed: null,
      missingHeader: ['层级']
    }
  ]
  const first = buildInventory(entries)
  assert.equal(first, buildInventory(entries))
  assert.match(first, /`docs\/process\/a\.md` \| L2 展开 \| 现行 \| 2026-12-01/)
  // 清单会被登记进规范注册表，从而进术语口径扫描：标题可能含历史口径词，故不放标题
  assert.ok(!first.includes('甲文档'))
  assert.match(buildLlms(entries), /甲文档/)
})

// ── 端到端：临时仓库 ──────────────────────────────────────────────

function makeFakeRepo() {
  const root = mkdtempSync(join(tmpdir(), 'kb-fixture-'))
  mkdirSync(join(root, 'docs', 'knowledge'), { recursive: true })
  mkdirSync(join(root, 'docs', 'process'), { recursive: true })
  writeFileSync(join(root, '.gitignore'), '/design/\n/docs/local-only-note.md\n', 'utf8')
  writeFileSync(
    join(root, 'docs', 'process', 'a.md'),
    '# 甲\n\n> **层级**：L2 展开\n> **最后核对**：2026-12-01\n> **上位文档**：无\n> **状态**：现行\n> **路径基准**：仓库根\n> **适用端**：双端\n',
    'utf8'
  )
  writeFileSync(join(root, 'docs', 'knowledge', 'README.md'), '# 知识库\n\n见 `docs/knowledge/map.md` 与 `docs/process/a.md`。\n', 'utf8')
  writeFileSync(
    join(root, 'docs', 'knowledge', 'map.md'),
    `${mapTable([goodMapRow({ 1: '`docs/process/a.md`' })])}\n`,
    'utf8'
  )
  writeFileSync(
    join(root, 'docs', 'knowledge', 'tasks.md'),
    `${simpleTable(TASK_COLUMNS, ['改点东西', '`docs/process/a.md`', '`node tools/run-tests.mjs`', '`check-kb`'])}\n`,
    'utf8'
  )
  writeFileSync(
    join(root, 'docs', 'knowledge', 'local-only.md'),
    `${simpleTable(LOCAL_ONLY_COLUMNS, ['踩坑台账', '.rivet/HANDOFF.md', '动手前', '含真实地址', '改读 map.md'])}\n`,
    'utf8'
  )

  const entries = collectEntries(root)
  writeFileSync(join(root, 'docs', 'knowledge', '_inventory.generated.md'), buildInventory(entries), 'utf8')
  writeFileSync(join(root, 'docs', 'knowledge', 'llms.txt'), buildLlms(entries), 'utf8')
  return root
}

test('checkKnowledgeBase 在指针与生成物一致时全绿', () => {
  const root = makeFakeRepo()
  const { findings } = checkKnowledgeBase({ rootDir: root, today: TODAY, baseDirs: [root] })
  assert.deepEqual(findings, [])
})

test('checkKnowledgeBase 在生成物被手改时报 KB-07', () => {
  const root = makeFakeRepo()
  writeFileSync(join(root, 'docs', 'knowledge', 'llms.txt'), '# 手改过的入口\n', 'utf8')
  const { findings } = checkKnowledgeBase({ rootDir: root, today: TODAY, baseDirs: [root] })
  assert.ok(findings.some((item) => item.includes('KB-07')))
})

test('checkKnowledgeBase 在清单收录不入库路径时报 KB-08', () => {
  const root = makeFakeRepo()
  const inventoryPath = join(root, 'docs', 'knowledge', '_inventory.generated.md')
  const entries = collectEntries(root)
  writeFileSync(
    inventoryPath,
    buildInventory([...entries, { path: 'design/x.md', cluster: 'subproject', title: null, level: null, status: null, reviewed: null, missingHeader: [] }]),
    'utf8'
  )
  const { findings } = checkKnowledgeBase({ rootDir: root, today: TODAY, baseDirs: [root] })
  assert.ok(findings.some((item) => item.includes('KB-08')))
})

test('孤儿在默认模式下只是警告，--strict 才拦', () => {
  const root = makeFakeRepo()
  // 新增一份真源簇文档，但没有任何入口指向它
  writeFileSync(join(root, 'docs', 'process', 'b.md'), '# 乙\n', 'utf8')
  const entries = collectEntries(root)
  writeFileSync(join(root, 'docs', 'knowledge', '_inventory.generated.md'), buildInventory(entries), 'utf8')
  writeFileSync(join(root, 'docs', 'knowledge', 'llms.txt'), buildLlms(entries), 'utf8')

  const relaxed = checkKnowledgeBase({ rootDir: root, today: TODAY, baseDirs: [root] })
  assert.deepEqual(relaxed.findings, [])
  assert.ok(relaxed.warnings.some((item) => item.includes('docs/process/b.md')))

  const strict = checkKnowledgeBase({ rootDir: root, today: TODAY, baseDirs: [root], strict: true })
  assert.ok(strict.findings.some((item) => item.includes('KB-09')))
})
