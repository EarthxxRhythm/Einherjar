import { checkCountConsistency, describeWarnSources, emitCountLine, isDirectRun as isDirectInvocation, parseCountLine } from './gate-cli.mjs'
import { spawnSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { existsSync, readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

// Windows 上 devecocli 是 .cmd，spawnSync 不带 shell 无法解析。
// 注意：这条仅适用于「shim 本身完好」的环境——见 resolveDevecoCliInvocation 的说明。
const USE_SHELL = process.platform === 'win32'

/** 本脚本所在的鸿蒙工程根（`apps/harmony`）。 */
const appRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
/** 仓库根（`apps/harmony` 的上两级）。 */
const repoRoot = path.resolve(appRoot, '..', '..')

/**
 * 解析 devecocli 的调用方式，返回 { command, prefixArgs, useShell }。
 *
 * 背景（2026-10-12 本机实测）：Windows 上 npm 生成的 `devecocli.cmd` 是标准 shim，
 * 内部以 `node` 启动 `node_modules/@deveco/deveco-cli/cli.js`。但该行里的 `node` 在
 * 本机环境被解析到不存在的 `tianshu-runtime.exe`（相对 cwd），于是
 * `spawnSync('devecocli', ['--version'], { shell: true })` 以 exit 1 失败，门禁据此
 * 误报「PATH 中未找到 devecocli」—— 而 devecocli 确实在 PATH 中（Git Bash 里直接
 * 执行同一条命令可正常返回 1.3.4）。
 *
 * 所以优先从 PATH 中的 npm 安装目录解析出 cli.js，用当前 node 进程直调，绕开 shim
 * 与 cmd.exe；解析不到时才回退为直接调用 `devecocli`。
 */
export function resolveDevecoCliInvocation() {
  const pathDirs = String(process.env.PATH || '')
    .split(path.delimiter)
    .filter((dir) => dir !== '')

  for (const dir of pathDirs) {
    const cliJs = path.join(dir, 'node_modules', '@deveco', 'deveco-cli', 'cli.js')
    if (existsSync(cliJs)) {
      return { command: process.execPath, prefixArgs: [cliJs], useShell: false }
    }
  }

  return { command: 'devecocli', prefixArgs: [], useShell: USE_SHELL }
}

/**
 * 计算文件内容哈希（sha256），文件不存在时返回 null。
 *
 * 用途：判定「构建有没有改写某个文件」。这里刻意用内容 sha256，而不是 `git hash-object`
 * 的 blob 哈希，也不比对任何写死的绝对基线——判据是「构建前 == 构建后」这条不变式，
 * 与文件当前是否脏、历史上某次哈希是多少都无关。
 */
export function fileSha256(filePath) {
  if (!existsSync(filePath)) {
    return null
  }
  return createHash('sha256').update(readFileSync(filePath)).digest('hex')
}

/**
 * 纯判定：比较构建前后的内容哈希。未变返回 null；变了返回方向性说明。
 *
 * 「构建前不存在、构建后出现」与「构建前存在、构建后被删除」都算改写——
 * 只对「存在且哈希相等」放行，避免文件被凭空生成或被删时静默通过。
 */
export function describeProfileDrift(before, after) {
  if (before === after) {
    return null
  }
  if (before === null) {
    return `构建前不存在、构建后出现（sha256=${after}）——build 写出了 build-profile.json5`
  }
  if (after === null) {
    return `构建前存在、构建后被删除（sha256=${before}）——build 删掉了 build-profile.json5`
  }
  return `build 改写了 build-profile.json5（构建前 sha256=${before}，构建后 sha256=${after}）`
}

function runCommand(command, args, cwd = process.cwd(), useShell = false) {
  const result = spawnSync(command, args, {
    cwd,
    encoding: 'utf8',
    shell: useShell
  })

  const output = `${result.stdout || ''}${result.stderr || ''}`.trim()
  return {
    status: result.status ?? 0,
    output
  }
}

function parseOutput(raw) {
  if (raw === '') {
    return 'No output.'
  }
  return raw
}

/**
 * 探测 devecocli 是否可用，返回版本号字符串；不可用返回 null。
 * 本仓库约定 HarmonyOS 构建走 deveco-cli（AGENTS.md「提效约定」），不裸跑 hvigorw。
 */
function detectDevecoCli(invocation) {
  const probe = runCommand(
    invocation.command,
    [...invocation.prefixArgs, '--version'],
    process.cwd(),
    invocation.useShell
  )
  if (probe.status !== 0) {
    return null
  }
  return parseOutput(probe.output).split(/\r?\n/)[0].trim()
}

function main() {
  // 所有步骤的相对路径都按 `apps/harmony` 解析。从仓库根调用时旧实现会得到 10 条
  // 「Cannot find module …tools/content/build-content.mjs」——**看着红但不是**，
  // 比假绿省不了事，还会让人花半小时去查一个不存在的回归。
  // 这里直接切到本脚本所在工程根，调用者 cwd 不再影响结果。
  try {
    process.chdir(appRoot)
  } catch (error) {
    throw new Error(`[build-gates] 无法进入工程根 ${appRoot}：${error instanceof Error ? error.message : String(error)}`)
  }

  const repoRoot = process.cwd()
  const argv = process.argv.slice(2)
  const skipBuild = argv.includes('--skip-build')

  // ---- 安全不变式：build 不得改写 build-profile.json5 ----
  // 该文件含真实签名材料（证书路径 + 密码密文），工作区常带用户未提交改动（M），
  // 所以判据只能是「构建前 hash == 构建后 hash」，不能是任何写死的绝对基线：
  // 文件本就脏时绝对基线会误报（或反过来掩盖 build 真的改写了文件），
  // 且那等于把用户资产的当前状态当成门禁输入。
  // 全程只读该文件：不写、不回退、不暂存（用户未提交资产）。
  const profilePath = path.join(repoRoot, 'build-profile.json5')
  const profileHashBefore = fileSha256(profilePath)

  const steps = [
    {
      // 计数单位：生成的**动作条目数**（ok=N 表示 N 条动作进了生成物）。
      name: 'content build',
      requireCount: true,
      command: 'node',
      args: ['tools/content/build-content.mjs'],
      help: '修正 content/exercises/*.jsonl 里的数据错误后重试，关注报错行号中的 id/file/line。'
    },
    {
      // 计数单位：**注册页面数**（ok=N 表示 N 个注册页通过 @Entry 校验）。
      name: 'main page check',
      requireCount: true,
      command: 'node',
      args: ['tools/check-main-pages.mjs'],
      help: '确认 main_pages.json 内所有 @Entry 页面路径正确存在且每页仅有一个 @Entry。'
    },
    {
      name: 'git whitespace/style',
      command: 'git',
      args: ['diff', '--check'],
      // `git diff --check` 成功时**本就零输出**（它只在有行尾空白时才说话）。
      // 零输出判红只适用于「本该打点东西」的脚本，否则会把这道门禁误判成没执行。
      quietOnSuccess: true,
      // 必须显式给仓库根：main() 已 chdir 到 apps/harmony，沿用 cwd 只会查这个子树，
      // 悄悄把「全仓行尾空白」缩小成「鸿蒙子树行尾空白」。
      cwd: repoRoot,
      // 计数单位：**1 = 全仓一次行尾空白检查**（不是“检查了多少文件”）。
      // `git diff --check` 成功时本就不输出任何东西，所以数量由这里给出：
      // ok = 1 次整体检查，fail = 它报出的问题行数（正常为 0）。
      countAs: 'git-whitespace',
      countFrom: (text) => {
        // 三类行分开数，谁也不丢：
        //   fail = 真正的行尾空白报告（`path:12: trailing whitespace.` / `indent with spaces.`）
        //   warn = CRLF 归一化提示（`warning: ... will be replaced by LF`）——不是缺陷，但是信号
        //   ok   = 1（本门禁的单位是“全仓一次行尾空白检查”）
        // 早期版本把 warning 行计成 fail（得出假 fail=11），后来改成直接过滤（丢信号）；
        // 现在改成三数并存：不过滤、不误判，warn 可回归。
        const lines = text.split(/\r?\n/).filter((line) => line.trim().length > 0)
        const warnings = lines.filter((line) => line.startsWith('warning:'))
        const problems = lines.filter((line) => !line.startsWith('warning:'))
        return { ok: 1, fail: problems.length, warn: warnings.length }
      },
      help: '清理制表符/尾随空白后重跑。'
    },
    {
      // 计数单位：**路径断言条数**（ok=N 表示核过 N 条断言）。
      name: 'doc dead-refs',
      requireCount: true,
      command: 'node',
      args: ['tools/check-dead-refs.mjs'],
      help: '文档/配置里引用了仓库内已不存在的路径。改为当前路径；若该引用本就是「已归档/已删除」说明，请在同一句带上失效措辞（脚本据此豁免）。'
    },
    {
      // 计数单位：**1 = 整体判定**（该门禁按“全部裸引用都有定义”一次性判定，不枚举条目）。
      name: 'web css vars',
      requireCount: true,
      command: 'node',
      args: ['../../tools/check-web-css-vars.mjs'],
      help: 'web 站点 CSS 引用了未定义的变量（var(--x) 无 fallback 且无 --x: 定义）。357b9d5 曾因此让圆角/过渡/间距整体失效。修法：在 web/src/index.css 的 :root 兼容层补上定义（颜色指向 @theme），或给引用加 fallback。'
    },
    {
      // 计数单位：**1 = 整体判定**（规范登记表整体一致）。
      name: 'spec registry',
      requireCount: true,
      command: 'node',
      args: ['tools/check-specs.mjs'],
      help: '注册表与规范文档头部不一致。修法：文件不存在改注册表路径；缺头部补 6 行（层级/最后核对/上位文档/状态/路径基准/适用端）；状态不一致统一两处。'
    },
    {
      // 计数单位：**1 = 整体判定**（术语闸门整体通过，内部按规则逐条判但出口是 0/1）。
      name: 'glossary',
      requireCount: true,
      command: 'node',
      args: ['tools/check-glossary.mjs'],
      help: '按 [GL-xx] 定位：GL-01 术语（复盘→回顾）GL-02 云后端事实（AGC 不得作后端）GL-03 凭据文件名（supabase.json）GL-04 必须登记。现行层改真文；历史材料同行补失效措辞；规则依据见 docs/glossary.md §3/§5。'
    },
    {
      // 计数单位：**文档份数**（ok=N 表示 N 份知识库文档通过一致性检查）。
      name: 'knowledge base',
      requireCount: true,
      command: 'node',
      args: ['../../tools/check-kb.mjs'],
      help: '知识库（docs/knowledge/）指针腐烂。KB-02/03 列与枚举改错；KB-06 指针指向已不存在的文件；KB-07 生成物被手改或文档增删后没重新生成（跑 node tools/build-kb-index.mjs）；KB-08 清单收录了 .gitignore 覆盖的路径。维护纪律见 docs/knowledge/README.md。'
    },
    {
      // 计数单位：**逐项比对条目数之和**（21 对等关系 + 3 豁免 + 18 屏目录 + 6 服务端事件 + 6 契约事件 + 4 政策文本 + 8 渠道映射 + 4 首练卡 id + 5 头像色键 = 75）。
      name: 'dual-platform parity',
      command: 'node',
      args: ['tools/check-parity.mjs'],
      // 已接 gate-cli 的计数行（`[gate] parity ok=N fail=M`）；缺了就是没真正执行。
      requireCount: true,
      help: '双端对等清单与代码不一致。修法：新屏加到 docs/process/dual-platform-parity.md 的对等清单，或加进已知不对称表并写清理由与复核方式；上架身份不一致时对齐 applicationId 与 bundleName。'
    },
    {
      // 计数单位：**1 = 整体判定**（规则引擎按全部规则扫描后给一个结论）。
      name: 'code rules',
      requireCount: true,
      command: 'node',
      args: ['tools/check-code-rules.mjs'],
      help: '按 [rule-id] 定位：RT=路由 SV=服务 AR=分层 DS=设计系统。规则说明见 docs/process/engineering-standards.md 同名章节。确属架构例外时加入 EXEMPTIONS 并写明 reason/ref；存量色值债只能用 --write-baseline 追加，不得手工编辑基线。'
    },
    {
      name: 'content gif regression',
      requireCount: true,
      command: 'node',
      args: ['--test', 'tools/content/build-exercise-gifs-photo.test.mjs', 'tools/content/exercise-photo-sources.test.mjs', 'tools/content/build-exercise-gifs-3d.test.mjs'],
      help: '动作演示素材（实拍/3D 双线）的合成不变量回归：帧块/时长/无缝/白底/round-trip。三套测试均自给 fixture（3D 线零外部依赖；实拍线 ffmpeg 缺失时显式 skip），CI 无 npm/ffmpeg/Chrome 也能跑。'
    }
  ]

  // 非 fail-fast：每一步都跑完再汇总。原因：门禁之间有依赖（知识库清单由生成器产出，
  // 生成器坏了会连带 glossary/specs 红），fail-fast 只会看到第一个症状。
  // 先收集每条步骤的**执行结果**，再统一打印与汇总。
  //
  // 关键：汇总行由 entries 数组 reduce 出来，而不是另算一遍——两套独立计算就有两套出错的可能，
  // 上面那版就出过「子行 fail=11 / 汇总 fail=0」的自相矛盾。现在结构上不可能不一致。
  // 每条 entry 也保留自身 status 与计数，供 checkCountConsistency 做**数据完整性**断言
  // （某条自称 fail>0 而退出码是 0 —— 数据本身在说谎）。
  const entries = []
  for (const step of steps) {
    const result = runCommand(step.command, step.args, step.cwd ?? process.cwd())
    const text = String(result.output ?? '')
    const entry = {
      step: step,
      status: result.status,
      output: text,
      gateName: step.countAs === undefined ? step.name : step.countAs,
      counts: null,
      failure: null,
    }

    // 零输出 = 该脚本没真正执行（历史成因：入口守卫只比字符串，经联结调用时 main() 不跑）。
    if (result.status === 0 && text.trim().length === 0 && step.quietOnSuccess !== true) {
      entry.failure =
        '[build-gates] 零输出且 exit 0：该门禁没有真正执行（入口守卫失效？路径不同写法？）\n' +
        '建议: 用真实路径直接跑一次该脚本；预期它至少打一行 [gate] <name> ok=N fail=M warn=N。'
      entries.push(entry)
      continue
    }
    if (result.status !== 0) {
      entry.failure = `[build-gates] ${step.name} failed (exit ${result.status})\n${parseOutput(text)}\n建议: ${step.help}`
      entries.push(entry)
      continue
    }

    entry.counts = typeof step.countFrom === 'function' ? step.countFrom(text) : parseCountLine(text)
    if (entry.counts === null) {
      entry.failure =
        `[build-gates] ${step.name} 通过但未输出可解析计数行（预期 [gate] <name> ok=N fail=M warn=N）\n` +
        '建议: 在该脚本正常结束处调用 gate-cli.mjs 的 emitCountLine，并在该步骤声明计数单位。'
      entries.push(entry)
      continue
    }
    const mismatch = checkCountConsistency(result.status, entry.counts)
    if (mismatch !== null) {
      entry.failure = `[build-gates] ${entry.gateName} ${mismatch}`
    }
    entries.push(entry)
  }

  // 打印与汇总读的是同一个数组。
  const failures = entries.filter((entry) => entry.failure !== null)
  const passedEntries = entries.filter((entry) => entry.failure === null)
  for (const entry of entries) {
    if (entry.failure !== null) {
      console.error(entry.failure)
      continue
    }
    console.log(`[build-gates] ${entry.step.name} passed`)
    // 规范形态再打一遍：无论计数来自子脚本还是 node:test 汇总，顶层输出里每道门禁都有
    // 一行 `[gate] <name> ok=N fail=M warn=N`，验收时无需翻子进程输出。
    emitCountLine(entry.gateName, entry.counts.ok, entry.counts.fail, entry.counts.warn)
  }
  const warnTotal = entries.reduce((sum, entry) => sum + (entry.counts === null ? 0 : entry.counts.warn), 0)

  /**
   * 打印汇总计数行，并在有 warn 时跟一行**来源限定**。
   *
   * 为什么需要这一行：`[gate] gates ... warn=10` 会被读成「11 道门禁里有 warn」，
   * 于是有人会去逐个查——实际全部来自 git 的 CRLF 提示。一行限定能省掉这次翻找，
   * 同时不把 warn 升级成需要逐一解释的东西（warn 语义目前只有一种，见 test-environments.md）。
   */
  function emitGateSummary(passedCount, failedCount) {
    emitCountLine('gates', passedCount, failedCount, warnTotal)
    if (warnTotal <= 0) return
    const sources = describeWarnSources(entries)
    if (sources.length > 0) {
      console.log(`[build-gates] 上面汇总的 warn 只来自：${sources}（不阻断）`)
    }
  }
  if (failures.length > 0) {
    emitGateSummary(passedEntries.length, failures.length)
    throw new Error(
      `[build-gates] ${failures.length} 道门禁未通过：${failures.map((entry) => entry.step.name).join(', ')}`,
    )
  }

  // ---- ArkTS 编译门禁 ----
  // 历史问题：这里曾只准备 DevEco 环境就打印 "hvigorw baseline check passed"，
  // 从未真正调用编译器 —— 于是「main_pages.json 注册了 5 个不存在的页面」
  // 这类 HEAD 级破损长期潜伏。现在改为真实编译，且无法编译时绝不声称通过。
  if (skipBuild) {
    emitGateSummary(passedEntries.length, 0)
    console.warn('[build-gates] ⚠ --skip-build：ArkTS 编译门禁被显式跳过，产物未经编译验证。')
    console.warn('[build-gates] ⚠ --skip-build：build-profile.json5 的「构建前后不变」不变式本次未验证。')
    console.warn('[build-gates]   仅在明确已知编译状态时使用；提交前请去掉该参数。')
    return
  }

  const invocation = resolveDevecoCliInvocation()
  const version = detectDevecoCli(invocation)
  if (version === null) {
    throw new Error(
      '[build-gates] ArkTS 编译门禁无法执行：devecocli 不可用（注意：这不是「不在 PATH」）。\n' +
      `已尝试: ${invocation.command} ${[...invocation.prefixArgs, '--version'].join(' ')}\n` +
      '本仓库约定 HarmonyOS 构建走 deveco-cli（AGENTS.md「提效约定」）。\n' +
      '建议: 先确认 `devecocli --version` 可用；必要时重装 npm i -g @deveco/deveco-cli；确需跳过请显式传 --skip-build。'
    )
  }

  console.log(`[build-gates] ArkTS 编译门禁：devecocli ${version}`)
  const build = runCommand(
    invocation.command,
    [...invocation.prefixArgs, 'build', '--modules', 'entry@default', '--build-mode', 'debug'],
    repoRoot,
    invocation.useShell
  )
  // 不变式判定先于编译结果判定：build 失败但把签名配置改坏了，更值得先报。
  const profileHashAfter = fileSha256(profilePath)
  const profileDrift = describeProfileDrift(profileHashBefore, profileHashAfter)
  if (profileDrift !== null) {
    throw new Error(
      `[build-gates] 安全不变式被破坏：${profileDrift}\n` +
      '判据是「build 前 hash == build 后 hash」，与绝对基线无关（此处不比对任何写死的哈希）。\n' +
      `构建退出码: ${build.status}\n` +
      '建议: 先查 devecocli 是否在 build 期间重写签名配置；不要用 git checkout/stash/restore 还原该文件'
      + '——它是用户未提交资产（含真实签名材料）。'
    )
  }
  console.log(`[build-gates] build-profile.json5 构建前后未变（sha256=${profileHashAfter === null ? '不存在' : profileHashAfter}）`)

  if (build.status !== 0) {
    throw new Error(
      `[build-gates] ArkTS 编译失败 (exit ${build.status})\n` +
      `${parseOutput(build.output)}\n` +
      '建议: 以上是真实编译输出；修编译错误本身，不要用 git stash / checkout 清空工作区来绕过门禁。'
    )
  }
  console.log('[build-gates] ArkTS 编译通过')
  emitGateSummary(passedEntries.length + 1, 0)
}

// 仅在直接执行本文件时运行门禁；被 import（例如单测）时只暴露工具函数。
// 判据对两侧都取 realpath（见 tools/gate-cli.mjs）：只比字符串时，经 C: 联结 / subst /
// 大小写不同路径调用会判 false → main() 不跑 → 零字节输出 + exit 0（假绿）。
const isDirectRun = isDirectInvocation(import.meta.url)

if (isDirectRun) {
  try {
    main()
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error))
    // 异常路径也要留可解析计数行：调用方据此判红，而不是「没输出所以当作没事」。
    emitCountLine('gates', 0, 1)
    process.exit(1)
  }
}
