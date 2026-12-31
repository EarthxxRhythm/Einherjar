# 知识库 · 概念到真源

> **层级**：L2 展开
> **最后核对**：2026-12-05
> **上位文档**：`docs/process/engineering-constraints.md`（L1，冲突以 L1 为准）
> **状态**：现行
> **路径基准**：表中路径均相对仓库根，统一用正斜杠
> **适用端**：双端

## 这张表解决什么

「这件事的权威说法在哪？」——同一个概念在仓库里可能有三处描述（代码、文档、会话记录），只有一处是裁定源。本表把每件事的裁定源钉在一个路径上，并写明**它什么时候会失真**（会漂移）与**怎么看出来已经失真**（失效信号）。

**用法**：先按「概念」列 grep 本表 → 读「权威真源」那一份 → 不安心时看「失效信号」列的判据。

**维护纪律**：

- 改一条知识的真源，只改那一份；本表只改指针，不复制内容。
- 新增概念才加行；同一概念不许多行（`check-kb` 会拦重复）。
- 「最后核对」= 上一次**打开真源核对本行仍然成立**的日期，不是抄写日期。写过未来日期会被拦。
- 「权威真源」列可以写多个路径，但只有第一个是裁定源，其余是同一事实的配套材料。
- 真源已经作废的行不删——改成「已被取代」并写清替代品，删了就没人知道曾经有过这一版。

## 主表

| 概念 | 权威真源 | 类型 | 适用端 | 状态 | 最后核对 | 会漂移 | 失效信号 |
|---|---|---|---|---|---|---|---|
| 工程约束总纲（代码边界 / 服务归属 / 构建命令） | `docs/process/engineering-constraints.md` | 规范 | 双端 | 现行 | 2026-12-05 | 代码目录结构、服务名单、构建命令 | 新建的目录或服务没出现在「服务归属」表；文中命令与 `apps/harmony/tools/check-gates.mjs` 实际调用的不一致 |
| 规范的层级与强制方式 | `docs/spec-registry.md` | 索引 | 双端 | 现行 | 2026-12-05 | 注册表行、文件头部状态、自动检查列 | `check-specs` 报「注册表列出的文件不存在」或「状态不一致」；新增规范没登记却被人当规范引用 |
| 术语与口径（唯一真源） | `docs/glossary.md` | 规范 | 双端 | 现行 | 2026-12-05 | 标准词、事实口径、云后端形态 | `check-glossary` 报 GL-01/GL-02/GL-03；同一屏内出现两个同义词并存 |
| 跨端数据契约（快照字段与语义） | `contracts/README.md` | 契约 | 双端 | 现行 | 2026-12-05 | 字段名、类型、版本号、信封层数 | 一端能解析、另一端解析失败；`check-parity` 报字段不对称；信封字段数与迁移不一致 |
| 快照表结构与 RLS | `server/supabase/migrations/20261004000000_snapshots.sql` | 契约 | 双端 | 现行 | 2026-12-05 | 表结构、策略、列名 | 迁移新增文件但两端字段映射没跟着改；匿名带 key 能读到别人数据（RLS 失效） |
| 内容库与镜像表结构 | `server/supabase/migrations/20261101000000_content_library.sql`、`server/supabase/migrations/20261101000001_snapshot_mirror.sql` | 契约 | 双端 | 现行 | 2026-12-05 | 表结构、字段、同步键 | 云端实测行数与本地 JSONL/快照不一致；镜像表查询报缺列 |
| 后端部署与运维 | `server/deploy/README.md` | 运维 | 双端 | 现行 | 2026-12-05 | 服务器地址、容器数、证书到期、环境变量清单 | 按手册执行失败；证书/容器数量与本机实测不符；`.env.template` 与部署文档变量表分叉 |
| 登录与云同步验证 | `docs/process/auth-verification.md` | 规范 | 双端 | 现行 | 2026-12-05 | 验证优先级、沙盒降级条件 | 按文档验证通过但真机登录 401；`CloudEnvironment` 的后端判定分支与本文件描述不符 |
| 双端对等清单 | `docs/process/dual-platform-parity.md` | 规范 | 双端 | 现行 | 2026-12-05 | 页面数、Screen 目录数、上架身份 | `check-parity` 报新屏未登记；一端加了屏另一端没有对应物却没进「已知不对称」表 |
| 鸿蒙代码细则（rule id） | `docs/process/engineering-standards.md` | 规范 | 仅鸿蒙 | 现行 | 2026-12-05 | rule id 与实际检查项 | `check-code-rules` 报出的 rule id 在文档里搜不到（或反之）；有文档规则但无脚本执行 |
| 鸿蒙官方 ArkTS 规则摘录 | `docs/process/harmonyos-default.md` | 规范 | 仅鸿蒙 | 现行 | 2026-12-05 | SDK 版本与 API 约定 | SDK 升级后文中 API 已废弃；编译期出现文中未提及的强制限制 |
| 测试环境与设备边界 | `docs/process/test-environments.md` | 事实 | 双端 | 现行 | 2026-12-05 | 模拟器版本、设备型号、取图方式 | 按步骤起不来模拟器；设备连接命令与脚本实际调用不一致 |
| 鸿蒙页面注册事实源 | `apps/harmony/entry/src/main/resources/base/profile/main_pages.json` | 事实 | 仅鸿蒙 | 现行 | 2026-12-05 | 页面路径、`@Entry` 数量 | `check-main-pages` 报注册页文件不存在或一页多 `@Entry`；文档里另有一份手写页面清单 |
| 鸿蒙路由事实源 | `apps/harmony/entry/src/main/ets/app/AppRoutes.ets` | 事实 | 仅鸿蒙 | 现行 | 2026-12-05 | 路由常量名与取值 | 代码里出现硬编码路由字面量；注册表页面与路由常量对不上 |
| 安卓端工程约束 | `apps/android/CONVENTIONS.md` | 规范 | 仅安卓 | 现行 | 2026-12-05 | 端结构、凭据注入链路 | 新增模块没登记；`BuildConfig` 字段名与文档不一致 |
| 鸿蒙应用级服务归属 | `apps/harmony/entry/src/main/ets/common/services/CONVENTIONS.md` | 规范 | 仅鸿蒙 | 现行 | 2026-12-05 | 服务清单、singleton/flush 约定 | 新增服务未登记；出现绕过 singleton 的第二实例 |
| 鸿蒙跨功能领域逻辑归属 | `apps/harmony/entry/src/main/ets/shared/CONVENTIONS.md` | 规范 | 仅鸿蒙 | 现行 | 2026-12-05 | 领域逻辑落点、ANTI-PATTERNS | 领域逻辑写进 common/ 或页面；ANTI-PATTERNS 里的写法重新出现 |
| 鸿蒙通用组件约定 | `apps/harmony/entry/src/main/ets/components/CONVENTIONS.md` | 规范 | 仅鸿蒙 | 现行 | 2026-12-05 | 组件清单、触控尺寸、AppButton 厚底规则 | 页面里自建按钮而不用 AppButton；触控尺寸低于约定值 |
| 底部导航（几何 / 状态 / 动效） | `design/04_component_specs/bottom_nav.md` | 规范 | 双端 | 现行 | 2026-12-05 | 几何常量（52/44/218）、弹簧参数、Tab 表项数 | `tools/check-nav-parity.test.mjs` 报两端常量不一致；改了一端的 `NavMetrics`/`FtNavMetrics` 而另一端没跟；底栏多出第五格 |
| 鸿蒙训练页边界 | `apps/harmony/entry/src/main/ets/features/workout/pages/CONVENTIONS.md` | 规范 | 仅鸿蒙 | 现行 | 2026-12-05 | 训练页数量与职责 | 出现第三套训练页；预览被改成独立路由页 |
| 鸿蒙训练编排归属 | `apps/harmony/entry/src/main/ets/features/workout/services/CONVENTIONS.md` | 规范 | 仅鸿蒙 | 现行 | 2026-12-05 | 编排服务职责、ANTI-PATTERNS | 页面直接写编排逻辑；同一状态在两处维护 |
| 动作内容源与生成物 | `docs/cloud/内容导入说明.md` | 事实 | 双端 | 现行 | 2026-12-05 | JSONL 种子源与生成物路径 | 改了 JSONL 但生成物未重新构建；两端动作名解析结果不一致 |
| 内容构建与校验 | `apps/harmony/tools/content/build-content.mjs` | 事实 | 双端 | 现行 | 2026-12-05 | 校验规则、生成物路径 | `check-gates` 的 content build 段报错；新增字段没进校验 |
| 内容库读取链路与本地表设计 | `docs/cloud/content-database-schema.md` | 事实 | 仅鸿蒙 | 现行 | 2026-12-05 | 适配接口、回退链路 | 读到的动作数与 JSONL 不一致；出现第二套数据源适配 |
| 内容同步（远端 manifest 与整包导入） | `docs/cloud/content-sync-foundation.md` | 事实 | 双端 | 部分失效 | 2026-12-05 | 同步协议、回退策略 | 文中描述的三步链路与 `server` 迁移实际提供的能力不一致时，以迁移与部署手册为准 |
| 演示媒体资产三处口径 | `docs/cloud/media-assets-granularity.md` | 事实 | 双端 | 现行 | 2026-12-05 | 资产命名、落点、上传范围 | 设备端/仓库/云服务器三处命名不一致；GIF 只在一处存在 |
| 动作库扩容数据源（许可评估） | `docs/cloud/外部健身数据源评估.md` | 证据 | 双端 | 现行 | 2026-12-05 | 外部数据源许可与可用性 | 采用了一个不在「采用」列的数据源；数据源 LICENSE 变更 |
| 动作与视频自建库方案 | `docs/cloud/动作视频自建数据库方案.md` | 事实 | 双端 | 部分失效 | 2026-12-05 | 内容承载形态 | 方案假设「硬编码计划动作」时，现网已走 JSONL 与内容库——以 `docs/cloud/内容导入说明.md` 为准 |
| 历史云后端配置手册 | `docs/cloud/cloud-setup.md` | 事实 | 仅鸿蒙 | 已被取代 | 2026-12-05 | — | 已被取代：2026-10-28 后端改定为自托管 Supabase，照此文配置会指向不存在的服务与错误凭据文件 |
| 发布构建、签名与 AGC 平台侧操作 | `docs/release/release-build-runbook.md` | 运维 | 双端 | 现行 | 2026-12-05 | 构建命令、签名材料路径、控制台步骤 | `check-release-readiness` 报前置条件不满足；签名材料路径与工作区实际位置不符 |
| 安卓签名与商店提交 | `docs/release/android-signing-and-store.md` | 运维 | 仅安卓 | 现行 | 2026-12-05 | 签名配置、商店材料要求 | 商店新增必填项；keystore 路径或别名变更 |
| 备案（网站 / 公安） | `docs/release/beian-website.md`、`docs/release/beian-materials.md`、`docs/release/gongan-beian-form.md` | 运维 | 不适用 | 现行 | 2026-12-05 | 备案号、域名解析、停站状态 | 收到整改通知；域名解析或 Caddy 站点块与文档不一致 |
| 软著材料 | `docs/release/software-copyright.md`、`docs/release/software-copyright-manual.md`、`docs/release/software-copyright-form.md` | 运维 | 不适用 | 现行 | 2026-12-05 | 代码行数、材料格式、申请表字段 | 版权中心要求变更；材料里的版本号与 `docs/CHANGELOG.md` 不一致 |
| 应用市场上架表单材料 | `docs/release/app-platform-form-materials.md` | 运维 | 双端 | 现行 | 2026-12-05 | 平台表单字段、资质要求 | 商店新增必填项；表单文案与当前应用名称/包名不一致 |
| 云调试自动化 | `docs/release/cloud-debug-automation.md` | 运维 | 仅鸿蒙 | 现行 | 2026-12-05 | 调试入口、自动化脚本参数 | 按文中步骤连不上云调试；脚本参数与工具实际输出字段不符 |
| 上架截图清单 | `docs/release/store-listing-screenshot-checklist.md` | 运维 | 双端 | 现行 | 2026-12-05 | 截图数量、尺寸、拍摄版本 | 商店改规格；截图里的界面已与当前主线不符 |
| 凭据轮换 | `docs/security/credential-rotation.md`、`docs/security/credential-rotation-log.md` | 运维 | 不适用 | 现行 | 2026-12-05 | 凭据清单、轮换顺序 | 轮换后旧值仍留在某处；日志最后一条与最近一次实际轮换不符 |
| 全量模块化重构审计基线 | `docs/audit/module-audit/harmony.md`、`docs/audit/module-audit/android.md`、`docs/audit/module-audit/contracts.md`、`docs/audit/module-audit/server-functions.md`、`docs/audit/module-audit/tools-remotion.md`、`docs/audit/module-audit/web-site.md` | 证据 | 双端 | 现行 | 2026-12-05 | 行数、file:line 锚点 | 锚点行号指向的代码已改写（审计基线是一次快照，复核需重新取证而不是照抄结论） |
| 架构图集（PlantUML 源） | `docs/architecture/fittracker-diagrams.md` | 证据 | 双端 | 现行 | 2026-12-05 | 图的源文件与渲染产物 | 图里的模块与当前目录结构不符；`.puml` 与 `.svg` 不同步 |
| 系统构成与同步时序图 | `docs/diagrams/01-architecture.html`、`docs/diagrams/02-cloud-sync.html`、`docs/diagrams/03-content-pipeline.html`、`docs/diagrams/04-quality-gates.html`、`docs/diagrams/05-workout-session.html` | 证据 | 双端 | 现行 | 2026-12-05 | 拓扑节点、步骤数、时序分支 | 图里门禁步骤数与 `check-gates` 实际步数不一致；同步时序缺三值判定分支 |
| UI 验收口径（A/B/C/D） | `docs/ui/ui-acceptance-checklist.md` | 规范 | 双端 | 现行 | 2026-12-05 | 验收维度与判据 | 新增维度未登记；验收记录出现四项以外的结论 |
| 模拟器视觉回归操作 | `docs/ui/模拟器视觉回归说明.md` | 运维 | 双端 | 现行 | 2026-12-05 | 截图命令、比对阈值 | 按步骤取不到图；比对脚本参数已改 |
| 原型还原工作流 | `docs/prototype/restore-divergence-workflow.md`、`docs/prototype/motion-restore-workflow.md` | 规范 | 仅鸿蒙 | 现行 | 2026-12-05 | 还原判据、动效清单 | 原型稿更新后判据未跟着改；动效清单与实现不一致 |
| 官网（现行） | `web/README.md` | 事实 | 不适用 | 现行 | 2026-12-05 | 技术栈、构建产物、部署方式 | 部署来源目录变化；`web/` 构建脚本改名 |
| 官网静态站（旧版） | `site/README.md` | 事实 | 不适用 | 已被取代 | 2026-12-05 | — | 已被取代：线上已切到 `web/`，本目录只作对照基线与门禁被检对象 |
| 质量门禁流水线 | `apps/harmony/tools/check-gates.mjs` | 事实 | 双端 | 现行 | 2026-12-05 | `steps` 数组的内容与顺序 | 对外宣称的条数与 `steps` 实际长度不符——2026-11 审计记录过「宣称八条、实测九条」，本轮新增 knowledge base 一步后为十步；核对请直接数 `steps` |
| 根级单测总入口 | `tools/run-tests.mjs` | 事实 | 双端 | 现行 | 2026-12-05 | 分组与文件清单 | 新增测试文件没进分组；分组 cwd 与文件实际位置不符 |
| 版本说明 | `docs/CHANGELOG.md` | 索引 | 双端 | 现行 | 2026-12-05 | 版本号与条目 | 版本号与构建产物或商店版本不一致 |
| 活跃卡点登记 | `docs/blockers.md` | 索引 | 双端 | 现行 | 2026-12-05 | 卡点状态与日期 | 卡点已解决但没摘除；登记的建议工具已归档 |
| 产品需求文档（历史） | `docs/产品需求文档（PRD）.md` | 事实 | 双端 | 已被取代 | 2026-12-05 | — | 已被取代：2026-08-19 方案，页面与导航已被 `features/pencil/` 主线替换，只能作背景参考 |
| 官网视觉审查报告 | `docs/visual-audit-2026-11.md`、`docs/visual-audit-2026-11-11.md` | 证据 | 不适用 | 已被取代 | 2026-12-05 | — | 已被取代：审查针对当时版本，修复波已执行；现状以重跑 typecheck/构建/检测器的结果为准 |
| 旧官网复刻对照报告 | `docs/web-parity-report.md` | 证据 | 不适用 | 已被取代 | 2026-12-05 | — | 已被取代：官网已改为视觉叙事形态，复刻版已删除，报告只作历史档案 |
| QQ 登录凭据落位清单 | `docs/process/qq-appid-landing-checklist.md` | 运维 | 双端 | 部分失效 | 2026-12-05 | 凭据字段名、落位文件 | QQ 互联后台改字段；清单里的落位文件在代码中已改名 |
| 第三方登录资质申请 | `docs/process/thirdparty-qualification-guide.md` | 运维 | 双端 | 部分失效 | 2026-12-05 | 平台申请流程与材料要求 | 平台改流程或材料清单；申请已通过的项仍标「待申请」 |
| 认证链路回归覆盖现状 | `docs/process/regression-flow-status.md` | 证据 | 仅鸿蒙 | 部分失效 | 2026-12-05 | 已覆盖/未覆盖清单 | 是当时的状态快照而非规范；判断当前覆盖度应直接跑回归脚本 |
| 知识库入口与检索顺序 | `docs/knowledge/README.md` | 索引 | 双端 | 现行 | 2026-12-05 | 四份文件的分工 | 新增第五份知识库文档却没在入口说明；入口描述与实际文件不符 |
| 知识库全量清单（生成物） | `docs/knowledge/_inventory.generated.md` | 索引 | 双端 | 现行 | 2026-12-05 | 文档增删、头部状态 | 清单里出现磁盘上不存在的文件，或删了文档清单没重新生成（`check-kb` KB-07/KB-08） |
| 回顾页重构的开工前置与已推翻前提 | `docs/review-refactor-preconditions.md` | 证据 | 双端 | 现行 | 2026-12-06 | 开工前必须补齐的三项（`totalReps` 聚合、量纲口径、周趋势窗口）、WebP 体积实测口径、资产许可结论与其置信档位 | 三项前置已在代码里落地（`ReviewService.calculateTotalReps` / `formatVolumeTons` / `weeklyTrendLimit = 7`）后，本文件会变成「当时的决定」而不是「当前缺口」——判断现状请看代码与 `.rivet\COMMAND.md`；资产许可条款改了版本（尤其 BodyParts3D 两处原文冲突）时，4.x 节的结论整段失效 |
