# 菲特 项目约束

> **层级**：L1 权威
> **最后核对**：2026-10-28
> **上位文档**：无，本文为顶层
> **说明**：本文原名 `AGENTS.md`，内容为工程约束本体，与 AI 工具配置无关，故改用工程文档名；各目录就近约束同样由 `AGENTS.md` 改名为 `CONVENTIONS.md`
> **状态**：现行
> **路径基准**：文中 `apps\…`、`docs\…`、`server\…` 相对仓库根；标注 `cd apps/harmony` 之后的 `tools\…` 相对鸿蒙工程根
> **适用端**：双端

> 2026-10-12 monorepo 重组说明：鸿蒙工程位于 `apps/harmony/`，安卓位于 `apps/android/`，共享文档在仓库根 `docs/`。页面清单与 features 边界已按 `main_pages.json` 最新版校准；登录/注册已云端化（2026-10-28 起为自托管 Supabase，原华为 AGC 链路已整体移除），「训练目标」引导页已移除。本文只描述当前主线；历史设计、旧路由和已归档计划不作为实现依据。

## 项目概览

HarmonyOS Stage 模式的 ArkUI 健身训练应用，中文本地化、本地存储 + 账号云同步（自托管 Supabase：认证服务 + Postgres 整包快照）。应用记录训练组数/次数/重量，计算 Epley 1RM，并保存目标、计划、训练会话、回顾与备份数据。

技术栈：ArkTS/ArkUI、`@kit.ArkData` preferences、Stage Ability、ohosTest。

## 当前代码边界

```text
apps/harmony/entry/src/main/ets/
├── app/                  # 启动、路由常量、应用壳
├── features/
│   ├── pencil/           # 当前视觉主线：登录、首页、计划、训练（含预览覆盖层）、回顾、个人页
│   ├── welcome/          # 欢迎页
│   ├── exercise/         # 动作库与动作详情
│   ├── body/             # 身体数据
│   ├── settings/         # 设置
│   └── workout/          # 训练完成、摘要及训练流兼容服务
├── shared/               # 跨功能内容、计划、回顾、备份、云同步和内存仓库
├── common/               # 稳定服务：认证（Supabase/沙盒双实现）、会话、云环境探测、计划/训练持久化、设计令牌
└── components/           # 可复用 ArkUI 组件
```

`apps/harmony/entry/src/main/resources/base/profile/main_pages.json` 是页面注册的唯一事实来源；`app/AppRoutes.ets` 是代码中的路由常量来源。新页面必须同时满足：文件存在、注册到 `main_pages.json`、由 `AppRoutes` 或明确的父页面引用。

页面统一放在 `features/<feature>/pages/`；Tab 内容等无 `@Entry` 的界面体放 `features/<feature>/components/`。当前注册页面的完整清单以 `main_pages.json` 为准（本文不再复制，避免与事实源漂移）。

界面体组件：`features/pencil/components/` 下按 `*Content` 命名的组件，供 `PencilAppShell` 与对应薄壳注册页复用；`features/body/components/`、`features/settings/components/` 同理。训练预览为 `features/pencil/pages/PencilPreviewPage.ets` 中的 `PencilPreviewContent`（无 `@Entry`，由 `PencilAppShell.build()` 在 `Stack` 内以 `if (showPreview)` 条件渲染成覆盖层，不注册路由。**不是 `bindContentCover`**——该方案在设备上不可用）。

冷启动分流：未登录 → 登录页；已登录（无论有无目标）→ 主壳。原「训练目标」引导页已移除，无目标场景由首页空态承接。原「账号与同步」页已下线，退出登录并入设置页，同步改为登录后恒定自动。

旧的 `pages/Index`、`pages/ProfilePage`、旧认证页、旧标签栏、旧常量和未注册的旧功能页已经移除。不要重新创建历史壳，也不要把已归档页面加入主路由。

## 服务归属

- `common/services/`：preferences 持久化、认证（`AuthService` 门面：Supabase/沙盒双 Provider，按 `CloudEnvironment` 探测切换）、会话 token、用户资料、稳定的计划/训练 API。
- `shared/services/`：内容目录、计划引擎、首页/回顾派生数据、云同步（`CloudSyncService` 决策内核 + Supabase/沙盒快照存储）、备份、内存仓库和持久化降级组合。
- 认证与云同步的运行模式：`CloudEnvironment` 探测 rawfile 中的 `supabase.json`（存在 → Supabase 真实链路；缺失 → 沙盒降级、UI 明示演示模式）。Android 端等价配置由 `local.properties` 经 BuildConfig（`SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY`）注入，缺省空串即云端禁用。ohosTest 经 `AuthSyncTestGate` 强制沙盒，测试不触真实网络。
- `features/workout/services/`：仅放训练功能专属编排，以及新旧训练数据模型之间的兼容桥。

服务均使用模块级 singleton：`export default new ServiceName()`。调用方直接导入默认实例，禁止在页面或服务中再次 `new`。

现有兼容层（尤其 `WorkoutSessionPersistenceBridgeService` 和 `PersistenceFallbackService`）用于保护已有本地训练数据，除非明确完成数据迁移，不要删除或绕过。

## ArkUI / ArkTS 约定

- 页面使用 `@Entry @Component struct`；异步加载放在 `aboutToAppear()`，销毁时清理 timer/listener。
- 导航使用 `this.getUIContext().getRouter()`，路由名只引用 `AppRoutes` 常量。路由参数使用 `getParams()` 时必须显式声明类型并用 `try-catch` 处理缺失参数。
- 系统上下文通过 `getUIContext().getHostContext()` 获取并做空值保护；preferences API 的异步调用必须在成功写入后 `flush()`。
- 通用组件的颜色、字体、间距、圆角优先使用 `common/styles/DesignTokens.ets`；按压/淡入等动效语汇走 `common/styles/MotionIntent.ets`，形态别名走 `DuTokens.ets`，不要在单个组件中散落魔法值（13+ 处手写按压已收敛为该两层）。
- 所有新增用户可见文本使用中文；资源、权限和 API Level 变更要同步检查 `module.json5` 与资源目录。
- 保持 ArkTS strict mode：不使用 `any`、`unknown`、`as const`、`@ts-ignore`、`for..in`、解构声明、函数表达式、嵌套函数、`require`、`globalThis` 或对象索引访问；对象和数组使用显式接口/类型。
- import 必须位于文件顶部；优先使用官方 HarmonyOS API 和 ArkUI 组件。

## 清理规则

- 先查 `main_pages.json`、`AppRoutes.ets`、ArkTS import 和测试引用，再删除文件。
- 当前工作区已有的未提交改动属于用户资产；除非用户明确要求，不回退、覆盖、移动或删除这些文件。
- 仅因为文件名含有 `legacy` 不足以删除：先确认是否承载本地数据兼容、备份或测试契约。
- 生成的构建日志、模拟器输出和 `test_run/` 不属于源代码；清理它们前先确认不是用户要保留的验收证据。

## 常用检查

```powershell
cd apps/harmony    # 以下命令均须在鸿蒙工程目录下执行（tools/ 随工程下移，仓库根不再有 tools/）
node tools/check-main-pages.mjs
node tools/check-gates.mjs
devecocli build --product default
```

设备回归使用 `apps/harmony/tools/auth-regression.ps1` 或 `apps/harmony/tools/dev-smoke.ps1`；没有设备时至少运行路由检查、静态引用检查和可用的 ArkTS/ohosTest 构建。

## 规范在哪

全部规范载体见 `docs\spec-registry.md`（层级 / 状态 / 适用端 / 自动检查方式）；**口径与术语**见 `docs\glossary.md`（事实口径表、标准词、口径分层规则、GL 机器闸门）。写文档或注释前先确认用词属于哪一层（现行 / 历史 / 平台限定）。

本目录树下的就近约束——进入该目录改代码前**先读那一份**，与本文冲突时以本文（L1）为准：

| 目录 | 约束文件 | 管什么 |
|---|---|---|
| `common\services\` | `CONVENTIONS.md` | 应用级服务清单、singleton / flush / Context 约定 |
| `shared\` | `CONVENTIONS.md` | 跨功能领域逻辑归属 + ANTI-PATTERNS |
| `components\` | `CONVENTIONS.md` | 通用组件约定 + AppButton 厚底规则 |
| `features\workout\pages\` | `CONVENTIONS.md` | 训练页仅保留 2 页，禁建第二套主线 |
| `features\workout\services\` | `CONVENTIONS.md` | 训练编排归属 + ANTI-PATTERNS |

双端同步要求见 `docs\process\dual-platform-parity.md`；测试环境见 `docs\process\test-environments.md`；登录验证见 `docs\process\auth-verification.md`；代码细则（rule id）见 `docs\process\engineering-standards.md`。

**不知道某件事的真源在哪时**，先查 `docs\knowledge\README.md`：`map.md` 把每个概念钉到唯一权威源（含状态与失效信号），`tasks.md` 把常见改动映射到「先读什么 / 跑什么 / 哪道门禁会拦」，`local-only.md` 索引不入库的本机知识。知识库只放指针、不复制事实，与本文件冲突时仍以本文件（L1）为准。

## 构建与检查约定

- **HarmonyOS 构建走 `devecocli`**：scaffold/build/run/debug/devices/docs 均通过它，不裸跑 `hvigorw`、不凭训练数据猜 SDK API。
- **构建命令**（两条均实测通过）：default HAP `devecocli build --product default`（`BUILD SUCCESSFUL in 11s`）；ohosTest `devecocli build --modules entry@ohosTest --product default`（`BUILD SUCCESSFUL in 1min`，产物 `entry/build/default/outputs/ohosTest/entry-ohosTest-unsigned.hap`）。模块格式 `--modules <module>@<target>`；`--no-parallel` 由 devecocli 内部管理，不再显式传。对照：裸跑 `hvigorw assembleHap` 的后台任务曾挂起 17min 无产出，终止后 hvigor daemon 残留 `ESRCH` 坏状态，需等其自行恢复才能再次构建。`apps\harmony\tools\*.ps1` 与 `apps\harmony\tools\check-gates.mjs` 内部的历史 `hvigorw` 调用保持原样（改动有回归风险），但**新增流程一律走 `devecocli`**。

## 并行优先原则（2026-09-07 起）

工作量大或重复度高时，先判断能否并行：

1. 拆分成**互不重叠**的子单元（不同文件/不同屏/不同服务）。
2. **单写者纪律**：构建(assembleHap)、装 HAP、设备截图、git 提交只由主会话执行；并行工作单元只编辑各自文件并本地静态自洽。
3. 同文件、同设备、有数据依赖的任务不并行（会互相覆盖/串行化），显式说明原因。
4. 并行批次后统一编译 + 验收，达标才合并/提交。

多会话共用一条 master 时（2026-12-05 起补充）：

1. 本仓多个会话可同时向 master 提交；任何门禁/验收**不得假设工作区层面是干净的**。
2. 证据必须绑定到具体 sha（不是分支名、不是“当前工作区”）。
3. 报告需列出基线之后的非本任务提交，并注明每笔触及的顶层目录（`apps/` / `server/` / `.github/` / `docs/` / `tools/`）；触及 `apps/` 或 `.github/` 的必须单独说明影响，不能笼统归为“不影响构建”。
4. **交叉改动文件不得整文件提交**：当一个文件同时含两个会话的未提交改动时，必须逐 hunk 暂存（`git add -p`）或其他等价方式拆分，并在提交信息里写明本笔只含哪些改动。整文件 `git add` 会把另一个会话的半成品带进历史。验证方式：`git show <sha> -- <file>` 应只出现本任务的 hunk，他人改动仍在工作区。
5. **工作区有他人未提交改动时，禁止 `git checkout` / `reset` / `restore` 作用于该文件**。需要看某个版本时，先 `git show <sha>:<path>` 输出到临时文件并人工比对，**不得直接覆写工作区**。
6. **不得把「预存副本」当作安全网**：临时备份脚本事后无法审计（没人知道它当时存了什么、是否完整），安全网应当是“不做那个动作”。2026-12-05 已发生一次 `git checkout HEAD -- PencilAppShell.ets` 覆盖他人改动后靠预存副本恢复，表面上复原完整，但无法证明逐字节一致。
12. **提交生成物前，先确认它引用的每一份文件都已入库**（2026-12-06）：生成器扫描的是**工作区**，会把别人未跟踪/未提交的文档也收进清单。
  实例：`a8adcbe9` 提交了重新生成的 `docs/knowledge/_inventory.generated.md` 与 `llms.txt`，两者都收录了当时仍未跟踪的 `docs/ui/bottom-nav.md` / `docs/ui/buttons.md`——于是**干净检出后重新生成会与磁盘不符，KB-07 直接红**。
  提交前检查：`git ls-files --error-unmatch <清单里引用但你未提交的路径>`，或先看 `git status --porcelain` 里有没有 `??` 命中清单条目。
11. **无 BOM 的 `.ps1` 里不得写非 ASCII 注释**（2026-12-06）：Windows PowerShell 5.1 对无 BOM 脚本按 ANSI 解码，UTF-8 中文注释会变成乱码并**炸成语法错误**。
  这个坑的危险在于**报错指向语法而不是编码**——下一个人会去查括号、引号、`if` 结构，查一小时也想不到是编码。
  两条可选解：① 注释保持 ASCII；② 存为带 BOM 的 UTF-8 并在文件头显式声明编码。改这类脚本前后各跑一次解析（`pwsh -NoProfile -Command "$null=[scriptblock]::Create((Get-Content -Raw <path>))"` 或直接 `-WhatIf` 跑一次）。
10. **脚本读自带资源时的路径必须锚定脚本所在根，不得依赖 cwd**（2026-12-06）：HAP、模板、白名单、政策文本等，一律相对**脚本位置**解析。
  理由是同一个根因在一天内以两种面貌出现两次：`check-gates` 里的 `git diff --check` 跟随 cwd，把“全仓”静默缩成“子树”；`ohos-test.ps1` 的 `$DefaultHapPath` 也是相对路径，从仓根跑会让 summary 里的 `hap mtime/bytes` 变成假值或缺失——**刚加的新鲜度字段反被 cwd 污染**。
  同一根因反复出现，说明它不是 bug 而是一条缺失的约定。参照实现：入口 `process.chdir(appRoot)`，或显式传 `cwd: repoRoot`。
9. **不得为了演示/证明而往生产代码或真实数据里注入虚假状态**（2026-12-05）：需要演示某个失败路径时，用测试夹具或独立脚本，**且不得进入提交**。
  理由：演示一个只会发生一次的故障，代价是往生产里埋一个假故障。当天两次拒了同类诱惑：用假 sink 证明“通道已验证”、用假计数行演示交叉校验会变红。
  与它同源的判断：**不阻断的口子会吸引拿不准的东西**——2026-12-05 决定不给其它门禁扩散 `warn`，也不给“闸口关”加 `consent_off` 计数，都是因为多一个不阻断的位置，就会变成一个可以被解释掉的位置。
8. **不得改写已公开引用的提交历史**（2026-12-05）：禁止对已提交、且已被报告/对话引用过的 sha 执行 `amend` / `rebase` / `reset`；实现错了就新增一笔修正提交。
  理由不是洁癖，而是**证据绑 sha 是整个验收方法的前提**——改写完，报告里的 sha 在 `git log` 里查不到，事后无法核对。
  “一笔提交违反旧口径、下一笔修正”不是污点，它就是真实过程；抹掉它会让“什么时候改的、为什么改”不可审计。
  本仓多会话共用 master，因此不存在“只在本地未被引用”的例外。实例：2026-12-05 `ee54b546` 被 amend 为 `294794fd`，已报出的验收报告随之失效。
7. **指令的排队位置也是指令的一部分**（2026-12-05）：任务按 FIFO 一轮消费一条；把「只做这一件」发到队尾，会表现成“它不执行”，实际是还没轮到。凡是关键指令，发送后 `list_session_queue` 查一次位置，不在前 3 就用 `move_session_queued_message` 提到队首；**补充说明会稀释优先级**——反复发“只剩这一件”会把真正该执行的那条越推越后。
