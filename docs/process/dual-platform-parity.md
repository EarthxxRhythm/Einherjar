# 双端对等规范

> **层级**：L2 展开
> **最后核对**：2026-10-28
> **上位文档**：`AGENTS.md`（冲突以 L1 为准）
> **状态**：现行（3 项待裁决，见「已知不对称」）
> **路径基准**：两端路径均相对仓库根
> **适用端**：双端

## 为什么需要这份文档

本仓库是双端同构：鸿蒙 19 个注册页、安卓 20 个 Screen 目录，跑同一套业务。但 `apps\android\` 下此前**一份 `.md` 都没有**——安卓端改代码的人拿不到任何书面约束。

结果是「一端做了、另一端没做」类缺陷反复出现。这类缺陷单看一端看不出来：代码本身没错，错的是另一端没有对应物。本文件把对等关系显式化，并由 `check-parity.mjs` 校验文件级存在性。

## 对等清单（鸿蒙 19 个注册页 ↔ 安卓 20 个 Screen 目录）

鸿蒙侧事实源：`apps\harmony\entry\src\main\resources\base\profile\main_pages.json`
安卓侧事实源：`apps\android\app\src\main\java\com\fittracker\app\ui\screens\` 下的目录

| # | 鸿蒙页 | 安卓 Screen | 对等 |
|---|---|---|---|
| 1 | `features\pencil\pages\PencilSplashPage` | `splash\SplashScreen` | ✅ |
| 2 | `features\welcome\pages\PencilWelcomePage` | `welcome\WelcomeScreen` | ✅ |
| 3 | `features\pencil\pages\PencilLoginPage` | `auth\LoginScreen` | ✅ |
| 4 | `features\pencil\pages\PencilRegisterPage` | `auth\RegisterScreen` | ✅ |
| 5 | `features\pencil\pages\PencilHomePage` | `home\HomeScreen` | ✅ |
| 6 | `features\pencil\pages\PencilPlanPage` | `plan\PlanScreen` | ✅ |
| 7 | `features\pencil\pages\PencilPlansPage` | `plans\PlansScreen` | ✅ |
| 8 | `features\pencil\pages\PencilPlanGroupDetailPage` | `plangroup\PlanGroupScreen` | ✅ |
| 9 | `features\pencil\pages\PencilActivePage` | `active\ActiveScreen` | ✅ |
| 10 | `features\workout\pages\WorkoutCompletePage` | `complete\CompleteScreen` | ✅ |
| 11 | `features\pencil\pages\PencilReviewPage` | `review\ReviewScreen` | ✅ |
| 12 | `features\exercise\pages\ExerciseLibraryPage` | `library\LibraryScreen` | ✅ |
| 13 | `features\exercise\pages\ExerciseDetailPage` | `exercise\ExerciseDetailScreen` | ✅ |
| 14 | `features\body\pages\BodyDataPage` | `body\BodyScreen` | ✅ |
| 15 | `features\pencil\pages\PencilProfilePage` | `profile\ProfileScreen` | ✅ |
| 16 | `features\pencil\pages\PencilProfileEditPage` | `profile\ProfileEditScreen` | ✅ |
| 17 | `features\settings\pages\PencilSettingsPage` | `settings\SettingsScreen` | ✅ |
| 18 | `features\settings\pages\LegalDocPage` | `legal\LegalDocScreen` | ✅ |
| 19 | `app\PencilAppShell`（应用壳，非内容页） | `FtApp.kt`（根，非 screen 目录） | ⚠️ 见已知不对称 1 |
| — | `features\pencil\pages\PencilPreviewPage`（**非注册页**，壳内条件渲染） | `workout\WorkoutPreviewScreen`（主流程为壳内覆盖层；路由保留作深链落地页） | ⚠️ 见已知不对称 2 |
| — | **（无对应）** | `preferences\TrainingPreferencesScreen` | ⚠️ 见待裁决 1 |

## 已知不对称（豁免表）

**每条必须带「理由」与「复核方式」两列**，`check-parity.mjs` 会校验这两列非空——空白的豁免等于没写。

| # | 项 | 不对称内容 | 理由 | 复核方式 |
|---|---|---|---|---|
| 1 | 应用壳 | 鸿蒙 `app\PencilAppShell.ets` vs 安卓 `FtApp.kt` | 各自框架的根壳写法不同（ArkUI 常驻 `Stack` + 条件渲染覆盖层 vs Compose `Box` + `AnimatedVisibility` 覆盖 `NavHost`） | 两端启动链路人工核对：冷启动 → 主壳 → 四 Tab |
| 2 | 训练预览 | 两端主流程都是壳内覆盖层（底栏保持在位、当前 Tab 不变）；差异只剩安卓**额外**把 `workout` 注册成路由，仅供深链 `fittracker://workout` 整屏落地 | 深链能力此前已存在，删路由会让 `FtRoutesTest` / `FtNavTransitionsTest` 与既有深链失效；本轮只改主流程入口，不动路由表 | 交互一致性人工核对：从「计划」Tab 点中央训练键 → 底栏在位、返回后仍是「计划」；预览 → 开始训练 → 系统返回直接回壳层。深链核对：`adb shell am start -a android.intent.action.VIEW -d "fittracker://workout"` 仍落到整屏预览 |
| 3 | 训练偏好 | 安卓 `preferences\TrainingPreferencesScreen` 为独立屏，鸿蒙侧**无对应物** | 2026-10-27 实测：`grep '训练偏好\|TrainingPreference\|trainingPreference'` 于 `apps\harmony\entry\src\main\ets` **零命中**——不是内嵌在设置页，是尚未实现 | 鸿蒙侧重现该能力后从本表移除；在此之前安卓侧训练偏好改动**不需要**双端同步 |

## 裁决记录（Wave 3 已落定）

| # | 问题 | 为什么现在不能定 | 裁决方式 |
|---|---|---|---|
| 1 | ~~`TrainingPreferencesScreen` 在鸿蒙侧的对应物~~ | **已裁决 2026-10-27**：鸿蒙侧无对应实现（grep 零命中），已移入「已知不对称」表第 3 行 | — |
| 2 | ~~`plans\` / `plan\` 与鸿蒙两页的对应关系~~ | **已裁决 2026-10-27**：读两个文件的 KDoc 确认——`plan\PlanScreen`（原型 `fittracker-plan.html`，底部 tabbar 由壳层提供，是一级 Tab）↔ `PencilPlanPage`；`plans\PlansScreen`（原型 `fittracker-plan-detail.html`，`onBack` 返回，二级页）↔ `PencilPlansPage`；`plans` 的 `onOpen` → `planGroup?planId=` ↔ `PencilPlanGroupDetailPage` | — |
| 3 | 安卓侧是否已有 Kotlin 风格工具链（ktlint / detekt） | 只读了 `build.gradle.kts` 的依赖，未见相关插件 | grep `ktlint\|detekt` 于 `apps\android\`；若无则记为「安卓侧无代码风格门禁」缺口 |

## 身份与字段对齐（已确认事实）

来源：`apps\android\app\build.gradle.kts` 注释原文。

| 项 | 值 | 说明 |
|---|---|---|
| 上架身份 | `applicationId = "com.earthrhythm.fittracker"` | 「与鸿蒙侧 bundleName（`AppScope/app.json5`）统一 —— 备案 / 应用市场登记 / 签名标识都用它」 |
| 代码包名 | `namespace = "com.fittracker.app"` | 只决定 R 类与 BuildConfig 包名，**与上架身份无关**，勿混 |
| SDK | `minSdk = 24` / `targetSdk = 37` / `compileSdk = 37` | — |
| 微信 AppID 字段 | `wechat.appId`（local.properties）↔ 鸿蒙 `thirdparty.json` 的 `wechatAppId` | 「语义一致（同一开放平台应用的同一 AppID）」 |
| QQ AppID 字段 | `qq.appId`（local.properties）↔ 鸿蒙 `thirdparty.json` 的 `qqAppId` | QQ 回调 scheme 经 `manifestPlaceholders` 注入，不硬编码进 manifest |
| 云端配置 | 安卓 `local.properties` 的 `supabase.url` / `supabase.publishableKey` → `BuildConfig.SUPABASE_URL` / `BuildConfig.SUPABASE_PUBLISHABLE_KEY`（`apps\android\app\build.gradle.kts`）↔ 鸿蒙 `AppScope\resources\rawfile\supabase.json` 的 `url` / `publishableKey`（`SupabaseConfig.ets`） | 两端指向同一套自托管 Supabase 项目，凭据字段同名同义；配置均不入库（`.gitignore`） |

`check-parity.mjs` 校验 `applicationId` 与鸿蒙 `bundleName` 一致，不一致即红。

云端凭据链路（2026-10-28 复验）：安卓 `local.properties` → Gradle `buildConfigField` → `BuildConfig.SUPABASE_URL` / `BuildConfig.SUPABASE_PUBLISHABLE_KEY`；鸿蒙 `AppScope\resources\rawfile\supabase.json` → `SupabaseConfig`。两端读同一个自托管 Supabase 项目，缺配置即各自降级为沙盒（见 `docs\process\auth-verification.md`）。

## 埋点事件契约（三方同源）

埋点事件名、props 键与枚举值由**一处契约、三处载体**持有：`check-parity.mjs` 第 6 项校验三方（SQL ↔ 两端 catalog）逐事件、逐键、逐值一致，第 8 项再把三方与生成物 `contracts\telemetry-events.json` 逐事件、逐枚举值对齐——两者缺一不可（第 6 项在「SQL 与两端都被同步改过、只是忘了重新导出」时仍是绿的）：

| 载体 | 路径 | 作用 |
|---|---|---|
| 服务端白名单 | `server\supabase\migrations\20261205000000_telemetry_events.sql` | 落库前的唯一闸口：非法事件名 / 未知键 / 越界值一律**硬拒**（400 + `telemetry_reject:reason`），整行不落库；拒绝量不进库、从日志数 |
| 鸿蒙目录 | `apps\harmony\entry\src\main\ets\common\services\TelemetryEventCatalog.ets` | 客户端可上报的事件与键 |
| 安卓目录 | `apps\android\app\src\main\java\com\fittracker\app\data\telemetry\TelemetryEventCatalog.kt` | 同上 |
| 隐私政策（用户签认文本） | `apps\harmony\entry\src\main\resources\rawfile\legal\privacy-policy.txt`、`apps\android\app\src\main\assets\legal\privacy-policy.txt`、`apps\android\app\src\main\assets\legal\privacy-policy.en.txt`、`docs\legal\privacy-policy.md` | 第七节事件表必须与契约**同集**：实现了没披露 = 上线即违规；披露了没实现 = 对用户承诺了不存在的采集。`check-parity.mjs` 第 9 项校验 |
| 导出物（生成） | `contracts\telemetry-events.json` | `node tools\export-telemetry-catalog.mjs` 从迁移白名单生成，给客户端做发送前自校验；手改或未重新生成即红（`check-telemetry-sql.test.mjs` 比 SQL ↔ 导出物，`check-parity.mjs` 第 8 项比导出物 ↔ 三方） |

当前 6 个事件（已删 `launch`，不要加回去）：`login_success` / `home_empty_state_shown` / `plan_enabled` / `workout_started` / `workout_completed` / `review_viewed`。

为什么连服务端一起比：只比双端时，两端同时少发同一个事件仍是绿的——漏斗缺一段三个月都发现不了。任一端多、少、拼错、键名不一致、枚举值漂移都判红。

隐私红线（写进迁移注释与该表）：props 禁 `userId` / `phone` / `email` / `nickname` / `height` / `weight` / `bodyFat` / `measurements` / `planId` / `sessionId` / `weight_kg` / `reps` / `sets` / `duration` / 任何系统设备标识（OAID/AAID/UDID/deviceId）/ 任何自由文本。`planId`、`sessionId` 同样禁——它们能把事件与具体用户的训练内容关联。

开关当前**默认关闭**，依据是用户 2026-12-05 签认的 opt-in（不是「政策未定」——隐私政策已终审并入库，第七节写明默认关闭、需在设置页主动开启）。服务端 `telemetry_config.enabled = false` 时客户端写入不落库也不报错。放开开关属产品决策，不由客户端代码决定。

**prop 值分两条通道**：枚举型走字符串，数值型走真数字（鸿蒙 `telemetryNumberProp` / 安卓 `report(..., numbers = ...)`）。契约里 `workout_completed.exercise_count` 是 `integer`，服务端按 `jsonb_typeof(v_value) <> 'number'` 校验，发成 `"5"` 会被硬拒；反过来把枚举键发成数字也按「其他 props 问题」在本地丢弃。本地只挡形状（整数、非负），**区间白名单（1..500）只在迁移 SQL 与契约里定义**，不在客户端复刻。

上报体形状（两端 `TelemetryService.buildTelemetryPayload` 同口径，单测锁住）：单条对象，字段 `event_name` / `occurred_at` / `install_id` / `platform` / `app_version`。**无 props 的事件整条省略 `props` 字段，不得发 `[]`**——服务端按 `jsonb_typeof(new.props)` 校验，数组的类型是 `array` 不是 `object`，整行会被 `telemetry_reject('props_not_object')` 拒掉；而客户端 `isAllowed()` 对 `[]` 是放行的，本地看不出问题。

**上报有两个条件，缺一不发**（两端同口径）：① `sink` 已接线（有通道）；② 用户在设置里开了「匿名使用数据」（`SettingsService.anonymous` / `anonymousData`，**默认 false = opt-in**）。`TelemetryService.setAnonymousEnabled()` 只在设置服务的读设置 / 写设置处被镜像，上报层不自己读盘、不缓存第二份——这样「界面上的开关」与「真的发不发」是同一份值。**不得用 `sink` 是否存在代表用户意愿**：装上通道就无视用户开关，是最坏的一种「我们的实现很守规矩」。被闸口挡住时**不记任何 reason**（没请求、没坏载荷，记成任何一类都会污染「谁被拒了」的读数）；要判断是否被闸口挡住读 `isAnonymousEnabled()`，要分辨三种零上报靠发送条数 + 是否产生 reason（白名单外才会产生 `unknown_event`）。

**投递状态必须与计数分开写**：本轮不实现 `HttpTelemetrySink`（依赖迁移上线、token、重试队列，单独成任务），两端 `sink` 恒未接线，`report()` 在第一行早返回。因此「零上报」**不构成投递证据**，只能证明本地早返回。两端 `TelemetryService` 提供 `deliveryState()`（`wired` / `not_wired`）与 `requireWiredSink()`（未接线时抛错）：任何依赖「真的发出去了 / 真的没发」的测试或断言必须先在调用点过这道守卫，未接线就显式红或显式 skip，不得静默通过；本地计数类断言不受此限。

**六个 reason 的「现在能不能触发」要分开说**：四个本地校验类（`unknown_event` / `unknown_prop_key` / `enum_value_out_of_range` / `other_props`）在当前代码里**可触发**；两个通道类（`http_4xx` / `http_error`）**属预留**——它们只能经 `noteHttpStatus()` 递入，而该方法目前**全仓无生产调用方**（sink 不存在），只有单测直接调用。单测调它只是把计数分支显式覆盖，**不是「通道 side 已被验证」的证据**，不得据此报绿。

**客户端丢弃要按 reason 计数**（两端 `TelemetryService` 同口径）：四个本地校验类 `unknown_event` / `unknown_prop_key` / `enum_value_out_of_range` / `other_props`，两个通道回执类 `http_4xx` / `http_error`。计数只在内存里（不落盘、不上报），`dropSummary()` 给出一行可读摘要。为什么必须计数：丢弃本身是静默的，没有分类计数时「安卓少发一个事件」只能靠人肉比对漏斗。HTTP 侧的两条纪律：**4xx 不重试**（`isRetryableStatus` 对 4xx 返回 false，重发不会有不同结果）、**任何上报失败都不得冒泡**（不弹窗、不阻断、不影响登录与训练）。

## 隐私政策与埋点的对应关系

政策第七节「使用行为统计（可选）」列出的事件表就是用户签认的采集范围，**默认关闭、需用户在设置页主动开启**（opt-in 已定，不是待决项）。两道门禁把它钉住：

- `check-parity.mjs` 第 9 项：四份政策文本里的事件表与 `contracts/telemetry-events.json` **同集**——多一个（实现没披露）或少一个（披露没实现）都判红；
- 客户端闸口：`anonymous=false` 时一条也不发（见上节两条条件）。

⚠ 工程侧不改政策文本：条款措辞属产品 + 法务，改了就是替产品做合规承诺。**若将来接入真实 sink 并把事件表扩大，必须先改政策再改代码**，否则第 9 项与合规同时出事。

## 首练计划的启用时点（双端同口径）

**首次落草稿且有进度 或 整场训练完成**，两者任一先到即启用；只有「进训练页看一眼」不算。两个时点必须都在：鸿蒙只在退出训练页时落草稿，只靠草稿会漏掉「一次练完整场、直接进完成页」的用户——而那类人恰恰是首练完成度最高的一类。两端都走同一条判定（鸿蒙 `enableOnTrigger` / 安卓 `enableOnTrigger`），只在传参上区分触发来源（草稿 / 完成）。

## 首练卡固定动作集合（双端同值同序）

首页首练空态卡的 4 个动作按 **exerciseId** 固定（不是按名称）：
`ex_push_up` / `ex_bodyweight_glute_bridge` / `ex_plank` / `ex_mountain_climber`。
`check-parity.mjs` 第 7 项校验两端列表**逐项逐序**一致，并回查内容库种子
`apps\harmony\content\exercises\exercises.zh-CN.jsonl`，确认每个 id 真实存在。

| 载体 | 路径 |
|---|---|
| 鸿蒙 | `apps\harmony\entry\src\main\ets\shared\services\FirstWorkoutPlanService.ets`（`FIRST_WORKOUT_EXERCISE_IDS`） |
| 安卓 | `apps\android\app\src\main\java\com\fittracker\app\data\service\FirstWorkoutPlanService.kt`（`EXERCISE_IDS`） |

为什么不用名称匹配：鸿蒙有别名感知的 `resolveByName`，安卓没有等价物——按名称做就变成双端各写一套匹配，内容库改别名即漂。**名字可改，id 不改**；卡上的名称与肌群一律取自内容库对象。

两道降级（两端同口径）：id 未命中 → 剔除该动作；解析不足 3 个 → 整张卡不出现（回落到原有空态）并记一条本地日志。不允许「显示 4 个但只有 2 个能点」，也不允许白屏。

## 改动时的同步要求

1. **用户可见行为改动，双端都要落。** 只做一端的，提交信息必须写「仅 \<端\>」并说明原因（例：「仅鸿蒙：安卓侧待 Compose 版本升级后跟进」）。
2. **新增字段**：追四条链——写入 → 持久化 → 备份包 → 同步白名单 hash 视图，另一端同步。不在 hash 视图里则变更检测对该域失明。
3. **新增屏**：两端同时建，或在本文件的对等清单里登记为「单端独有」并给理由。
4. **合规文档**：字段进同步链路后，隐私政策两份副本（`docs\legal\privacy-policy.md` + `rawfile\legal\privacy-policy.txt`）都要改。
5. **视觉 token**：两端各自维护（鸿蒙 `DesignTokens.ets` / 安卓 `ui\theme\DuTokens.kt`），改配色要两端一起改。
6. **共享 UI 组件**：分段控件是双端同构的共享实现——鸿蒙 `components\SegmentedPill.ets` ↔ 安卓 `ui\components\FtSegmentedPill.kt`，几何计算另拆在同路径的 `SegmentGeometry.ets` / `FtSegmentGeometry.kt`（`resolveEven` / `resolveMeasured` 同公式、同边界约定：不可确定即返回零矩形并隐藏滑块）。动效 token `DURATION_SEG_SLIDE` 两端同值 220ms、同一 `EASE_PANEL` 曲线。**改任一侧必须同步另一侧。**

   当前调用点（2026-10-28 收敛）：回顾页周/月、肌肉模式、RIR-RPE；登录页模式切换；身体数据页签与趋势周期；训练完成页 RPE 1–10（唯一启用「每项常底」`showBaseCells` 的刻度选择器，未评价时必须无滑块）。

## 本文的验证边界

- 对等清单由 `check-parity.mjs` 校验**文件级存在性**：页面文件存在、Screen 目录存在、身份字段一致
- 埋点契约由同一脚本校验**集合级一致性**：事件名、props 键、枚举值三方相等；不校验上报时机与触发条件是否正确
- **行为等价无法静态验证**——同一功能两端交互是否一致，必须设备侧人工核对
- 待裁决 3 项已于 2026-10-27 全部裁决（见上表），本文件的对照表为**已确认契约**，不再是待定快照
