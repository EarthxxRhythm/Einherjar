// 门禁入口守卫与计数行的单测。
//
// 重点不是「函数能跑」，而是**经别的路径调用时不得静默返回通过**：
//   1. 同一条路径的不同写法（大小写 / `.` 段 / 正斜杠与反斜杠）必须判成「直接运行」；
//   2. 目录联结（`mklink /J`）与 subst 盘必须判成「直接运行」——这是历史上 16 个门禁
//      集体假绿的成因：只比字符串时它们判 false，main() 不跑，输出 0 字节、退出码 0；
//   3. 计数行必须可解析；解析不到时调用方应判红（parseCountLine 返回 null）。
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync, spawnSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

import { canonicalPath, checkCountConsistency, describeWarnSources, emitCountLine, isDirectRun, parseCountLine } from './gate-cli.mjs'

const toolsDir = resolve(import.meta.dirname)
const selfPath = join(toolsDir, 'gate-cli.mjs')

function captureCountLine(fn) {
  const lines = []
  const original = console.log
  console.log = (line) => lines.push(String(line))
  try {
    fn()
  } finally {
    console.log = original
  }
  return lines
}

test('isDirectRun：同一文件的不同写法都判成直接运行', function () {
  const url = pathToFileURL(selfPath).href
  assert.equal(isDirectRun(url, selfPath), true)
  assert.equal(isDirectRun(url, selfPath.toUpperCase()), true, '大小写不同也必须认')
  assert.equal(isDirectRun(url, `${toolsDir}/./sub/../gate-cli.mjs`), true, '含 . 与 .. 段也必须认')
  assert.equal(isDirectRun(url, selfPath.replace(/\\/g, '/')), true, '正斜杠写法也必须认')
  assert.equal(isDirectRun(url, join(toolsDir, 'check-parity.mjs')), false, '别的文件不得判成自己')
  assert.equal(isDirectRun(url, ''), false)
})

test('isDirectRun：经目录联结调用必须判成直接运行（历史上的假绿成因）', function () {
  if (process.platform !== 'win32') {
    // 非 Windows 用符号链接，语义等价
    const dir = mkdtempSync(join(tmpdir(), 'gate-link-'))
    try {
      const link = join(dir, 'tools-link')
      execFileSync('ln', ['-s', toolsDir, link])
      const viaLink = join(link, 'gate-cli.mjs')
      assert.equal(isDirectRun(pathToFileURL(viaLink).href, viaLink), true)
    } catch (error) {
      rmSync(dir, { recursive: true, force: true })
      throw error
    } finally {
      rmSync(dir, { recursive: true, force: true })
    }
    return
  }

  const dir = mkdtempSync(join(tmpdir(), 'gate-junction-'))
  const junction = join(dir, 'tools-junction')
  try {
    execFileSync('cmd', ['/c', 'mklink', '/J', junction, toolsDir], { stdio: 'ignore' })
    const viaJunction = join(junction, 'gate-cli.mjs')
    assert.equal(canonicalPath(viaJunction), canonicalPath(selfPath), '联结必须被展开成真实路径')
    assert.equal(isDirectRun(pathToFileURL(viaJunction).href, viaJunction), true)
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
})

test('isDirectRun：经 subst 盘调用必须判成直接运行', function () {
  if (process.platform !== 'win32') return
  const drive = 'R:' // 固定用 R:，避免随机盘符与并发冲突
  try {
    execFileSync('subst', [drive, toolsDir], { stdio: 'ignore' })
  } catch {
    return // 环境不允许 subst 时跳过（不是失败）
  }
  try {
    const viaSubst = `${drive}\\gate-cli.mjs`
    assert.equal(canonicalPath(viaSubst), canonicalPath(selfPath), 'subst 盘必须被展开成真实路径')
    assert.equal(isDirectRun(pathToFileURL(viaSubst).href, viaSubst), true)
  } finally {
    try {
      execFileSync('subst', [drive, '/D'], { stdio: 'ignore' })
    } catch {
      // 清理失败不影响断言结论
    }
  }
})

test('emitCountLine / parseCountLine：三数格式（ok/fail/warn）固定且可往返', function () {
  const lines = captureCountLine(() => emitCountLine('parity', 21, 0, 0))
  assert.deepEqual(lines, ['[gate] parity ok=21 fail=0 warn=0'])
  assert.deepEqual(parseCountLine(lines.join('\n')), { name: 'parity', ok: 21, fail: 0, warn: 0 })

  // warn 是独立信号：git 的 CRLF 归一化提示既不是 fail、也不该被丢掉
  const gitLines = captureCountLine(() => emitCountLine('git-whitespace', 1, 0, 12))
  assert.deepEqual(gitLines, ['[gate] git-whitespace ok=1 fail=0 warn=12'])
  assert.deepEqual(parseCountLine(gitLines.join('\n')), {
    name: 'git-whitespace',
    ok: 1,
    fail: 0,
    warn: 12,
  })

  // 多条时取最后一条（门禁可能先打中间计数）
  assert.deepEqual(
    parseCountLine('[gate] x ok=1 fail=0 warn=0\n噪声\n[gate] parity ok=3 fail=2 warn=1'),
    { name: 'parity', ok: 3, fail: 2, warn: 1 },
  )
  // 两数形态仍接受（历史脚本），warn 记 0
  assert.deepEqual(parseCountLine('[gate] legacy ok=5 fail=1'), { name: 'legacy', ok: 5, fail: 1, warn: 0 })
  // 零输出 / 无计数行 → null（调用方据此判红，不得当通过）
  assert.equal(parseCountLine(''), null)
  assert.equal(parseCountLine('[build-gates] content build passed'), null)
  // 负数/非数按 0 兜底，不产生 NaN
  const lines2 = captureCountLine(() => emitCountLine('x', Number.NaN, -3, Number.NaN))
  assert.deepEqual(lines2, ['[gate] x ok=0 fail=0 warn=0'])
})

test('经联结运行真实门禁：不得再出现「零字节输出 + exit 0」', function () {
  if (process.platform !== 'win32') return
  const dir = mkdtempSync(join(tmpdir(), 'gate-junction-run-'))
  const junction = join(dir, 'tools-junction')
  try {
    execFileSync('cmd', ['/c', 'mklink', '/J', junction, toolsDir], { stdio: 'ignore' })
    const viaJunction = join(junction, 'check-parity.mjs')
    const result = spawnSync(process.execPath, [viaJunction], { encoding: 'utf8' })
    const output = `${result.stdout ?? ''}${result.stderr ?? ''}`
    // 联结下 repoRoot 会算错（这是真实路径语义决定的），所以**不要求通过**；
    // 要求的是：不能静默。要么有可解析计数行，要么非零退出。
    const counted = parseCountLine(output)
    const silent = output.trim().length === 0
    assert.equal(silent, false, '经联结调用时不得零字节输出')
    assert.ok(
      counted !== null || result.status !== 0,
      `经联结调用必须「有计数行」或「非零退出」，实际：status=${result.status} output=${output.slice(0, 120)}`,
    )
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
})

test('checkCountConsistency：步骤自称有失败却 exit 0 → 判不一致', function () {
  // 这正是本次的真实现场：某步 `[gate] x ok=1 fail=11`，而汇总仍是 ok=11 fail=0 且 exit 0。
  const reason = checkCountConsistency(0, { ok: 1, fail: 11 })
  assert.notEqual(reason, null)
  assert.match(reason, /fail=11.*退出码为 0/)

  // 一致的情形
  assert.equal(checkCountConsistency(0, { ok: 1, fail: 0 }), null, 'fail=0 + exit 0 是一致的')
  assert.equal(checkCountConsistency(1, { ok: 1, fail: 3 }), null, 'fail>0 + 非零退出是一致的')
  assert.equal(checkCountConsistency(null, { ok: 0, fail: 2 }), null, '退出码未知时不臆断')
  assert.equal(checkCountConsistency(0, null), null, '没有计数就交给「缺计数」那条规则')
  assert.equal(checkCountConsistency(0, { ok: 0, fail: Number.NaN }), null)
})

test('describeWarnSources：汇总行里的 warn 只点名来源，不留“遍地 warn”的错觉', function () {
  const mk = (name, warn) => ({ gateName: name, counts: { ok: 1, fail: 0, warn: warn } })
  assert.equal(describeWarnSources([mk('a', 0), mk('b', 0)]), '')
  assert.equal(describeWarnSources([mk('git-whitespace', 12), mk('parity', 0)]), 'git-whitespace=12')
  assert.equal(describeWarnSources([mk('a', 2), mk('b', 3)]), 'a=2, b=3')
  // 没有计数的条目（零输出/失败）不得被当成 warn 来源
  assert.equal(describeWarnSources([{ gateName: 'x', counts: null }, mk('y', 1)]), 'y=1')
  assert.equal(describeWarnSources(null), '')
  assert.equal(describeWarnSources([]), '')
})
