# 知识库 · 任务到流程

> **层级**：L2 展开
> **最后核对**：2026-12-05
> **上位文档**：`docs/process/engineering-constraints.md`（L1，冲突以 L1 为准）
> **状态**：现行
> **路径基准**：表中路径均相对仓库根；命令里的相对路径已注明 cwd
> **适用端**：双端

## 这张表解决什么

`map.md` 回答「真相在哪」，本表回答「**我要动手时按什么顺序做、跑什么、谁会拦我**」。表里每一条命令都必须是仓库里真能跑通的——写一条跑不通的命令，比不写更糟：下一个人会以为是自己环境坏了。

**用法**：按「我要做」找行 → 按「先读」的顺序读（顺序即依赖关系，跳读会漏前置）→ 跑「跑什么」→ 红在哪一步就按报错里的 `help` 修。

## 主表

| 我要做 | 先读（按顺序） | 跑什么 | 哪道门禁会拦 |
|---|---|---|---|
| 改跨端数据字段 / 快照结构 | `contracts/README.md` → `docs/process/dual-platform-parity.md` → `server/deploy/README.md` | `cd apps/harmony && node tools/check-gates.mjs` | `check-parity`（字段与身份不对称）、`check-specs`（契约文档状态） |
| 鸿蒙新增或删除页面 | `docs/process/engineering-constraints.md`（清理规则）→ `apps/harmony/entry/src/main/ets/features/workout/pages/CONVENTIONS.md` | `cd apps/harmony && node tools/check-gates.mjs` | `check-main-pages`（注册与文件不匹配、一页多 `@Entry`）、`check-dead-refs` |
| 安卓新增屏幕 | `apps/android/CONVENTIONS.md` → `docs/process/dual-platform-parity.md` | `cd apps/harmony && node tools/check-parity.mjs` | `check-parity`（新屏未登记对等关系） |
| 改登录或云同步 | `docs/process/auth-verification.md` → `docs/cloud/supabase-sync-setup.md` → `server/deploy/README.md` | `cd apps/harmony && node tools/check-gates.mjs`；有设备时 `node tools/device-smoke.mjs` | `check-parity`、`check-code-rules`（SV 服务归属） |
| 改用户可见文案 / 新术语 | `docs/glossary.md`（§1 事实口径、§2 标准词、§3 分层、§5 GL 规则） | `cd apps/harmony && node tools/check-glossary.mjs` | `check-glossary`（GL-01 术语、GL-02 云后端事实、GL-03 凭据文件名） |
| 动作内容增删改 | `docs/cloud/内容导入说明.md` → `docs/cloud/content-database-schema.md` | `cd apps/harmony && node tools/content/build-content.mjs` | `check-gates` 的 content build 段；`check-content-parity`（两端内容不一致） |
| 改云侧表结构或策略 | `server/supabase/migrations/20261004000000_snapshots.sql` → `server/deploy/README.md` | 部署后按 `server/deploy/README.md` 的对账脚本实测 | 无自动门禁——迁移只在部署环境验证，落地前必须留下实测回执 |
| 轮换任何凭据 | `docs/security/credential-rotation.md` → `docs/security/credential-rotation-log.md` | `node tools/rotate-credential.mjs --help` | 无自动门禁——照手册顺序执行并补日志，否则只会在服务中断时发现 |
| 打 release 包 / 提审 | `docs/release/release-build-runbook.md` → `docs/release/android-signing-and-store.md` → `docs/release/store-listing-screenshot-checklist.md` | `cd apps/harmony && node tools/check-release-readiness.mjs` | `check-release-readiness`（build mode、签名材料、应用身份、产物） |
| 改官网（web） | `web/README.md` → `docs/legal/privacy-policy.md` | `cd web && npm run typecheck && npm run build`；`node tools/check-web-css-vars.mjs` | `check-web-css-vars`（CSS 变量裸引用）、`check-site` |
| 查某个模块为什么这样设计 | `docs/audit/module-audit/harmony.md`（或 `android.md` / `contracts.md` / `server-functions.md` / `tools-remotion.md` / `web-site.md`） | 无需运行——审计基线是快照，结论要回代码复核 | 无；但基线里的 `file:line` 锚点会随代码改写失效 |
| 查本会话之前踩过的坑 / 当前卡在哪 | `docs/knowledge/local-only.md` → 按它指向的本机文件读 | 无需运行 | 无；本机文件不入库，换机器就没有 |
| 提交前自检 | `docs/process/engineering-constraints.md`（构建与检查约定） | `node tools/run-tests.mjs` → `cd apps/harmony && node tools/check-gates.mjs` | 全部：内容构建、页面注册、空白、死链、规范注册表、术语、双端对等、代码规则、知识库、ArkTS 编译 |
| 只改了文档、不碰 ArkTS | `docs/knowledge/map.md`（确认改的是真源那一份） | `cd apps/harmony && node tools/check-gates.mjs --skip-build` | 死链、规范注册表、术语、知识库；PR 描述须写明本次未编译 |
| 补知识库（新增或作废一条知识） | `docs/knowledge/README.md`（维护纪律）→ `docs/knowledge/map.md` 表头 | `node tools/build-kb-index.mjs` → `node tools/check-kb.mjs` | `check-kb`（KB-02/03 列与枚举、KB-06 指针、KB-07 生成物同步） |
| 判断某份文档是否还能信 | `docs/knowledge/map.md` 的「状态」与「失效信号」两列 | 无需运行——`node tools/check-kb.mjs --strict` 可查未被任何入口指向的文档 | `check-kb`（KB-09 孤儿，仅在 `--strict` 下拦） |
