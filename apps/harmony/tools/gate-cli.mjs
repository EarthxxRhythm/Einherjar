#!/usr/bin/env node
// 门禁 CLI 的公共件：入口守卫 + 机器可读的计数行。
//
// 为什么需要单独一个文件（2026-12-05）：仓库里 16 个门禁脚本都用
//   `resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url))`
// 作为「是否直接运行」的判据。这个比较**只比字符串**，于是经 C: 联结 / subst /
// 大小写不同的路径调用时它判 false → `main()` 根本不执行 → **零字节输出 + exit 0**。
// 这就是「假绿」：CI 认为通过，实际一条检查都没跑。套一层 resolve 无效——resolve 只做
// 路径拼接与 `..` 归一，不会把联结展开成真实路径。
//
// 正确判据是对**两侧都取 realpath** 再比（Windows 上用 `realpathSync.native`，
// 它会把 8.3 短名、联结、subst 盘、大小写差异一并归一）。
import { realpathSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

/**
 * 把路径归一成「真实路径」。取不到时退回 `resolve`（宁可判成直接运行，也不要静默跳过检查）。
 *
 * @param {string} target
 * @returns {string}
 */
export function canonicalPath(target) {
  const absolute = resolve(target)
  try {
    return realpathSync.native(absolute)
  } catch {
    try {
      return realpathSync(absolute)
    } catch {
      return absolute
    }
  }
}

/**
 * 本文件是否被「直接运行」（而不是被 import）。
 *
 * @param {string} importMetaUrl 脚本里的 `import.meta.url`
 * @param {string} [entry] 覆盖入口路径（单测用；默认取 `process.argv[1]`）
 * @returns {boolean}
 */
export function isDirectRun(importMetaUrl, entry) {
  const argvEntry = entry === undefined ? process.argv[1] : entry
  if (argvEntry === undefined || argvEntry === null || String(argvEntry).length === 0) {
    return false
  }
  let selfPath
  try {
    selfPath = fileURLToPath(importMetaUrl)
  } catch {
    return false
  }
  return canonicalPath(argvEntry) === canonicalPath(selfPath)
}

/**
 * 打印机器可读的计数行。每个门禁**正常结束都必须打一行**，否则调用方（CI / check-gates）
 * 应当按「未执行」判红——零输出不是通过。
 *
 * 格式固定：`[gate] <name> ok=<n> fail=<n> warn=<n>`
 *
 * 为什么有第三个数 `warn`：把「不阻断但有信号」的情况直接过滤掉，等于把一个信号删了。
 * 实例：`git diff --check` 会把 CRLF 归一化提示打到 stderr——它不是行尾空白错误（不能算 fail），
 * 但也确实在说“这里有 CRLF 差异”（不该被悄悄丢掉）。warn 让它可数、可回归、不误判。
 *
 * @param {string} name 门禁短名（如 `parity`）
 * @param {number} ok 通过项数
 * @param {number} fail 失败项数
 * @param {number} [warn] 警告项数（不阻断，但要可见）
 */
export function emitCountLine(name, ok, fail, warn = 0) {
  const safeOk = Number.isFinite(ok) ? Math.max(0, Math.trunc(ok)) : 0
  const safeFail = Number.isFinite(fail) ? Math.max(0, Math.trunc(fail)) : 0
  const safeWarn = Number.isFinite(warn) ? Math.max(0, Math.trunc(warn)) : 0
  console.log(`[gate] ${name} ok=${safeOk} fail=${safeFail} warn=${safeWarn}`)
}

/**
 * 从一段输出里解析计数行。用于 check-gates 判定「子门禁是否真的跑了」。
 *
 * @param {string} output
 * @returns {{ok: number, fail: number}|null} 解析不到返回 null（调用方应判红）
 */
export function parseCountLine(output) {
  const text = String(output)
  // 三数形态优先；两数形态仍接受（历史脚本/第三方输出可能还没补 warn）。
  const withWarn = [...text.matchAll(/\[gate\]\s+([A-Za-z0-9_-]+)\s+ok=(\d+)\s+fail=(\d+)\s+warn=(\d+)/g)]
  if (withWarn.length > 0) {
    const last = withWarn[withWarn.length - 1]
    return { name: last[1], ok: Number(last[2]), fail: Number(last[3]), warn: Number(last[4]) }
  }
  const matches = [...text.matchAll(/\[gate\]\s+([A-Za-z0-9_-]+)\s+ok=(\d+)\s+fail=(\d+)/g)]
  if (matches.length > 0) {
    const last = matches[matches.length - 1]
    return { name: last[1], ok: Number(last[2]), fail: Number(last[3]), warn: 0 }
  }
  // `node --test` 的汇总块同样可解析：`ℹ tests N` / `ℹ pass N` / `ℹ fail N`。
  // 这类门禁不自己打 [gate] 行，但它的“跑了多少”是可核的——不要因此判它没执行。
  const tests = text.match(/ℹ\s*tests\s+(\d+)/)
  const pass = text.match(/ℹ\s*pass\s+(\d+)/)
  const fail = text.match(/ℹ\s*fail\s+(\d+)/)
  if (tests !== null && pass !== null) {
    return { name: 'node-test', ok: Number(pass[1]), fail: fail === null ? 0 : Number(fail[1]), warn: 0 }
  }
  return null
}

/**
 * 单条计数与它自己的退出码是否自洽（**数据完整性断言**，不是两套汇总互校）。
 *
 * 汇总行现在由同一条结果数组 `reduce` 出来（见 `check-gates`），结构上不可能与子行矛盾；
 * 本函数校验的是另一件事：**某条记录自称 fail>0，而它的进程退出码却是 0**。
 * 这种情况真实发生过（`git diff --check` 的 CRLF `warning:` 被计成 fail，步骤 exit 0），
 * 而它比“汇总算错”更危险——数据本身就在说谎时，汇总再自洽也只是把一个假数放大。
 *
 * 规则：`fail>0` 时退出码必须非零；不一致即视为门禁失败。
 *
 * @param {number|null} status 进程退出码（null 视为未知）
 * @param {{ok: number, fail: number}|null} counts 解析/计算出的计数
 * @returns {string|null} 不一致原因；一致返回 null
 */
export function checkCountConsistency(status, counts) {
  if (counts === null || counts === undefined) return null
  const fail = Number(counts.fail)
  if (!Number.isFinite(fail) || fail <= 0) return null
  // 拒绝 exit 0：明明报了自己有失败，进程却声称成功。
  if (status === 0) {
    return `自身计数 fail=${fail}，但进程退出码为 0（两层数据不一致）`
  }
  return null
}

/**
 * 描述「汇总行里的 warn 来自哪几步」。
 *
 * 用途：`[gate] gates ... warn=10` 会被读成「11 道门禁里都有 warn」，于是有人逐个去查；
 * 实际可能全部来自某一道（今天是 git 的 CRLF 提示）。这一行限定省掉那次翻找，
 * 但**不把 warn 升级成需要逐一解释的东西**（warn 目前只有一种语义）。
 *
 * @param {Array<{gateName: string, counts: {warn: number}|null}>} entries
 * @returns {string} 为空串表示没有 warn 需要说明
 */
export function describeWarnSources(entries) {
  if (!Array.isArray(entries)) return ''
  const parts = []
  for (const entry of entries) {
    if (entry === null || entry === undefined) continue
    const counts = entry.counts
    if (counts === null || counts === undefined) continue
    const warn = Number(counts.warn)
    if (!Number.isFinite(warn) || warn <= 0) continue
    parts.push(`${entry.gateName}=${warn}`)
  }
  return parts.join(', ')
}
