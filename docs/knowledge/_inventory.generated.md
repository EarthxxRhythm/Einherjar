# 知识库清单（生成物）

> 本文件由 `tools/build-kb-index.mjs` 生成，**不要手改**。
> 手改会被 `node tools/check-kb.mjs` 判红；重新生成：`node tools/build-kb-index.mjs`。
> 共 95 份文档：24 份带 6 行统一头部，71 份不带（模板、证据、子工程 README 不强制）。
> 头部字段：层级 / 最后核对 / 上位文档 / 状态 / 路径基准 / 适用端。缺头部不等于文档无效，只说明它不属于「规范」类。

## docs 根级（10）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/CHANGELOG.md` | — | — | — |
| `docs/README.md` | — | — | — |
| `docs/blockers.md` | — | — | — |
| `docs/glossary.md` | L2 展开 | 现行 | 2026-10-28 |
| `docs/review-refactor-preconditions.md` | — | — | — |
| `docs/spec-registry.md` | L1 权威 | 现行 | 2026-10-27 |
| `docs/visual-audit-2026-11-11.md` | — | — | — |
| `docs/visual-audit-2026-11.md` | — | — | — |
| `docs/web-parity-report.md` | — | — | — |
| `docs/产品需求文档（PRD）.md` | — | — | — |

## 知识库（4）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/knowledge/README.md` | L2 展开 | 现行 | 2026-12-05 |
| `docs/knowledge/local-only.md` | L2 展开 | 现行 | 2026-12-05 |
| `docs/knowledge/map.md` | L2 展开 | 现行 | 2026-12-05 |
| `docs/knowledge/tasks.md` | L2 展开 | 现行 | 2026-12-05 |

## 取证图（交互版，HTML）（5）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/diagrams/01-architecture.html` | — | — | — |
| `docs/diagrams/02-cloud-sync.html` | — | — | — |
| `docs/diagrams/03-content-pipeline.html` | — | — | — |
| `docs/diagrams/04-quality-gates.html` | — | — | — |
| `docs/diagrams/05-workout-session.html` | — | — | — |

## 工程流程与规范（9）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/process/auth-verification.md` | L2 展开 | 现行 | 2026-10-28 |
| `docs/process/dual-platform-parity.md` | L2 展开 | 现行（3 项待裁决，见「已知不对称」） | 2026-10-28 |
| `docs/process/engineering-constraints.md` | L1 权威 | 现行 | 2026-10-28 |
| `docs/process/engineering-standards.md` | L2 展开 | 现行 | 2026-10-27 |
| `docs/process/harmonyos-default.md` | L3 参考 | 现行 | 2026-10-27 |
| `docs/process/qq-appid-landing-checklist.md` | — | — | — |
| `docs/process/regression-flow-status.md` | — | — | — |
| `docs/process/test-environments.md` | L2 展开 | 现行（2026-11-07 鸿蒙补测：release signed HAP 装机启动已验证落到首页；ohosTest 全量 398 例实跑 Pass 397 / Failure 1——唯一失败 `ContentRepository::resolveByName` 系内容库 nameEn `Push Up` 与断言 `Push-Up` 的口径冲突，属既有缺陷——详见「本文的验证边界」鸿蒙段。2026-11-01 安卓补测：应用内启动已验证落到登录页；instrumented 断言已修绿——`setCurrentState` 主线程崩溃已修、`am instrument` 报 OK 2 tests，但 gradle `connectedDebugAndroidTest` 仍因 instrumentation 进程退出码 -1 判 FAILED，遗留待查——见「安卓：MuMu 模拟器」与「本文的验证边界」） | 2026-11-01 |
| `docs/process/thirdparty-qualification-guide.md` | — | — | — |

## 云与数据（8）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/cloud/cloud-setup.md` | L3 参考 | 已被取代 | 2026-10-28 |
| `docs/cloud/content-database-schema.md` | — | — | — |
| `docs/cloud/content-sync-foundation.md` | — | — | — |
| `docs/cloud/media-assets-granularity.md` | — | — | — |
| `docs/cloud/supabase-sync-setup.md` | L2 展开 | 现行 | 2026-10-28 |
| `docs/cloud/内容导入说明.md` | — | — | — |
| `docs/cloud/动作视频自建数据库方案.md` | — | — | — |
| `docs/cloud/外部健身数据源评估.md` | — | — | — |

## 构建与发布（13）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/release/android-signing-and-store.md` | — | — | — |
| `docs/release/app-platform-form-materials.md` | — | — | — |
| `docs/release/beian-materials.md` | — | — | — |
| `docs/release/beian-website.md` | — | — | — |
| `docs/release/cloud-debug-automation.md` | — | — | — |
| `docs/release/gongan-beian-form.md` | — | — | — |
| `docs/release/release-1.1.0-checklist.md` | — | — | — |
| `docs/release/release-build-runbook.md` | — | — | — |
| `docs/release/release-notes-1.1.0.md` | — | — | — |
| `docs/release/software-copyright-form.md` | — | — | — |
| `docs/release/software-copyright-manual.md` | — | — | — |
| `docs/release/software-copyright.md` | — | — | — |
| `docs/release/store-listing-screenshot-checklist.md` | — | — | — |

## 模块审计基线（6）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/audit/module-audit/android.md` | — | — | — |
| `docs/audit/module-audit/contracts.md` | — | — | — |
| `docs/audit/module-audit/harmony.md` | — | — | — |
| `docs/audit/module-audit/server-functions.md` | — | — | — |
| `docs/audit/module-audit/tools-remotion.md` | — | — | — |
| `docs/audit/module-audit/web-site.md` | — | — | — |

## 跨端契约（1）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `contracts/README.md` | — | — | — |

## 代码就近约束（进目录改代码前必读）（6）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `apps/android/CONVENTIONS.md` | L2 展开 | 现行 | 2026-10-28 |
| `apps/harmony/entry/src/main/ets/common/services/CONVENTIONS.md` | L2 展开 | 现行 | 2026-10-27 |
| `apps/harmony/entry/src/main/ets/components/CONVENTIONS.md` | L2 展开 | 现行 | 2026-10-27 |
| `apps/harmony/entry/src/main/ets/features/workout/pages/CONVENTIONS.md` | L2 展开 | 现行 | 2026-10-27 |
| `apps/harmony/entry/src/main/ets/features/workout/services/CONVENTIONS.md` | L2 展开 | 现行 | 2026-10-28 |
| `apps/harmony/entry/src/main/ets/shared/CONVENTIONS.md` | L2 展开 | 现行 | 2026-10-28 |

## 后端与运维（1）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `server/deploy/README.md` | — | — | — |

## UI 与视觉验收（10）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/ui/bottom-nav.md` | L2 展开 | 现行 | 2026-12-27（可见性反馈：提不透明度 + 底部 scrim） |
| `docs/ui/buttons.md` | L2 展开 | 现行 | 2026-12-05 |
| `docs/ui/design-standard.md` | — | — | — |
| `docs/ui/design-system-v2.md` | L2 展开 | 现行（令牌层已落地；组件层按 §5 试点推进） | 2026-12-26 |
| `docs/ui/midscene-regression-report-template.md` | — | — | — |
| `docs/ui/ui-acceptance-checklist.md` | L3 参考 | 现行 | 2026-10-28 |
| `docs/ui/ui-acceptance-record-template.md` | — | — | — |
| `docs/ui/ui-design-review-packet.md` | — | — | — |
| `docs/ui/ui-sample-spot-check.md` | — | — | — |
| `docs/ui/模拟器视觉回归说明.md` | — | — | — |

## 原型还原（4）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/prototype/motion-restore-workflow.md` | — | — | — |
| `docs/prototype/prototype-migration-wave1-understanding.md` | — | — | — |
| `docs/prototype/research-native-ui-restore-tooling.md` | — | — | — |
| `docs/prototype/restore-divergence-workflow.md` | — | — | — |

## 架构图集（1）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/architecture/fittracker-diagrams.md` | — | — | — |

## 凭据与安全（2）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/security/credential-rotation-log.md` | — | — | — |
| `docs/security/credential-rotation.md` | L2 运维 | — | 2026-10-28 |

## 阶段收尾（历史快照）（6）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/closeout/backup-closeout.md` | — | — | — |
| `docs/closeout/closeout-audit.md` | — | — | — |
| `docs/closeout/mvp-closeout.md` | — | — | — |
| `docs/closeout/phase3-roadmap.md` | — | — | — |
| `docs/closeout/phase3.5-candidate-evaluation.md` | — | — | — |
| `docs/closeout/旧页面治理清单.md` | — | — | — |

## 法务（3）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `docs/legal/README.md` | — | — | — |
| `docs/legal/privacy-policy.md` | — | — | — |
| `docs/legal/user-agreement.md` | — | — | — |

## 仓库根（2）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `CONTRIBUTING.md` | L2 展开 | 现行 | 2026-10-27 |
| `README.md` | — | — | — |

## 子工程 README（4）

| 文件 | 层级 | 状态 | 最后核对 |
|---|---|---|---|
| `apps/android/app/libs/README.md` | — | — | — |
| `apps/harmony/tools/visual-diff/README.md` | — | — | — |
| `site/README.md` | — | — | — |
| `web/README.md` | — | — | — |
