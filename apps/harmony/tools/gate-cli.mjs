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
 * 格式固定：`[gate] <name> ok=<n> fail=<n>`
 *
 * @param {string} name 门禁短名（如 `parity`）
 * @param {number} ok 通过项数
 * @param {number} fail 失败项数
 */
export function emitCountLine(name, ok, fail) {
  const safeOk = Number.isFinite(ok) ? Math.max(0, Math.trunc(ok)) : 0
  const safeFail = Number.isFinite(fail) ? Math.max(0, Math.trunc(fail)) : 0
  console.log(`[gate] ${name} ok=${safeOk} fail=${safeFail}`)
}

/**
 * 从一段输出里解析计数行。用于 check-gates 判定「子门禁是否真的跑了」。
 *
 * @param {string} output
 * @returns {{ok: number, fail: number}|null} 解析不到返回 null（调用方应判红）
 */
export function parseCountLine(output) {
  const text = String(output)
  const matches = [...text.matchAll(/\[gate\]\s+([A-Za-z0-9_-]+)\s+ok=(\d+)\s+fail=(\d+)/g)]
  if (matches.length > 0) {
    const last = matches[matches.length - 1]
    return { name: last[1], ok: Number(last[2]), fail: Number(last[3]) }
  }
  // `node --test` 的汇总块同样可解析：`ℹ tests N` / `ℹ pass N` / `ℹ fail N`。
  // 这类门禁不自己打 [gate] 行，但它的“跑了多少”是可核的——不要因此判它没执行。
  const tests = text.match(/ℹ\s*tests\s+(\d+)/)
  const pass = text.match(/ℹ\s*pass\s+(\d+)/)
  const fail = text.match(/ℹ\s*fail\s+(\d+)/)
  if (tests !== null && pass !== null) {
    return { name: 'node-test', ok: Number(pass[1]), fail: fail === null ? 0 : Number(fail[1]) }
  }
  return null
}

/**
 * 计数与退出码的一致性校验。
 *
 * 为什么需要：门禁是两层数据——**步骤自己的计数**（`[gate] x ok=N fail=M`）与**调度器的汇总**。
 * 两层不互相校验时会出现自相矛盾的输出：例如某步报 `fail=11`，而汇总仍是 `ok=11 fail=0` 且
 * exit 0。今天的实况是「假报 11」尚不可怕，可怕的是反过来——真 11 处问题却被汇总算成通过。
 *
 * 规则：**步骤自称有失败（fail>0）时，它的退出码必须非零**；两者不一致即视为门禁失败。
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
