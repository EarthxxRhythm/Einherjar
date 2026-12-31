# 资源来源与授权清单

> **层级**：L2 法律合规
> **最后核对**：2026-12-29
> **状态**：已清理（原 7 个待确认目录已裁定）
> **上位文档**：THIRD-PARTY-NOTICES.md

本文件记录仓库内**非代码资源**（图片、GIF、音视频、设计稿）的来源与授权状态。

## 一、动作演示素材（2026-10-28 裁定并清理；2026-12-29 AI 原创套系替换）

### 1.1 已移除：Gym Visual 线稿套系

**结论：授权链条不成立，已从仓库移除，不再分发。**

| 项 | 内容 |
|---|---|
| 版权方 | Gym Visual（© gymvisual.com），商业图库 |
| 取得途径 | 经 GitHub 数据集 `hasaneyldrm/exercises-dataset` 取得 |
| 为何不成立 | 该数据集无权转授 Gym Visual 的作品；下游再分发属于对原图库的侵权 |
| 移除范围 | 5 个目录共 115 个 GIF（见下表） |
| 移除日期 | 2026-10-28 |

| 已移除目录 | 文件数 |
|---|---|
| `apps/harmony/entry/src/main/resources/rawfile/exercise-gifs/` | 23 |
| `apps/harmony/entry/src/main/resources/rawfile/exercise-gifs-dark/` | 23 |
| `apps/harmony/entry/src/main/resources/rawfile/exercise-gifs-onpage/` | 23 |
| `apps/android/app/src/main/assets/exercise-gifs/` | 23 |
| `apps/android/app/src/main/assets/exercise-gifs-cut/` | 23 |
| 原始位置（随设计资产移出）`design/06_prototype_redraw/src/assets/exercise-gifs/` | 23 |

同时删除了两个只服务于线稿套系的派生脚本：
`build-exercise-gifs-dark.py`（深色底合成）、`build-exercise-gifs-onpage.py`（页面底色合成）。

> ⚠ **历史记录**：这批素材在 2026-05 至 2026-10 期间随公开仓库分发过，git 历史中仍有副本。
> 若权利人主张，需进一步用 `git filter-repo` 清理历史。当前处置只移除 HEAD，不再新增分发。

### 1.2 现行：AI 生成原创插画套系（2026-12-29 替换）

| 项 | 内容 |
|---|---|
| 来源 | **AI 生成原创插画**，本项目自有素材；**非 GymVisual 素材**，与 1.1 已移除的 Gym Visual 线稿套系无关 |
| 数量 | **119 条**，与内容库 119 个动作一一对应，全覆盖（含旧缺口「鸟狗式」`ex_bird_dog`） |
| 规格 | 深色背景（#171717）、目标肌红色高亮；姿势三档画幅：站立（含悬垂）3:4 竖屏、坐姿 1:1 方屏、躺卧 16:9 横屏（登记表双端 `ExerciseDemoAspect`，未登记默认站立档）；6 帧压缩，合计约 12.6 MB |
| 位置 | `rawfile/exercise-gifs-photo/`（119）、`apps/android/app/src/main/assets/exercise-gifs-photo/`（119，由 `tools/sync-exercise-gifs-to-android.mjs` 同步） |
| 目录名 | `exercise-gifs-photo` 为旧实拍套系的目录名，**有意保留不改名**：catalog 常量、同步脚本、双端解析路径均指向此名，改名收益为零而全线失效风险高；「photo」字样不再代表素材类型，以本节为准 |

### 1.3 已替换：free-exercise-db 实拍套系（历史）

旧套系为 free-exercise-db（Unlicense 公共领域，`https://github.com/yuhonas/free-exercise-db`）
实拍照片生成的 101 条 GIF，2026-12-29 已被 1.2 的 AI 原创套系整体替换，不再随包分发。
其映射表 `apps/harmony/tools/content/exercise-photo-sources.json`（101 条）与生成脚本
`build-exercise-gifs-photo.mjs` 保留作历史来源登记与管线记录，不再是素材全集；
`tools/content/exercise-photo-sources.test.mjs` 已改为断言 119 全覆盖
（素材目录 / catalog / 内容库三方 119，旧映射表为其子集）。

`ExerciseGifCatalog` 的解析规则与 Android 端 `PhotoGifCatalog` 一致：只查
`exercise-gifs-photo/` 一组，未命中回退 `DEFAULT_EXERCISE_GIF_ID`（`barbell-deadlift`）。

**新增或替换素材的流程**：新素材按 1.2 规格生成（深色背景、目标肌红色、姿势三档画幅），
放入 `rawfile/exercise-gifs-photo/`，在 catalog 增加同名条目，姿势非站立档时双端
`ExerciseDemoAspect` 同步登记，再跑 `node tools/sync-exercise-gifs-to-android.mjs`
同步 Android；素材数变化时同步更新本节与 119 相关断言。

旧实拍管线的展示级模式（`build-exercise-gifs-photo.mjs --profile showcase`，480px 光流插帧、
产物仅落 `test_run/` 白名单目录、不进安装包）随脚本保留，参数与护栏见脚本 `--help`。

### 1.4 3D 演示素材线（2026-11-01 起，与现行素材线并存）

**来源：本项目自建程序化人形（零外部素材许可风险）**——不用真人照片、不引入任何
外部 3D 角色/动画素材（Mixamo 等需账号下载且再分发条款受限，明确排除）。

| 项 | 内容 |
|---|---|
| 渲染链 | 纯 Node 软件渲染：姿势（分段链）→ slerp 插值 50 帧（25fps/40ms 定版，镜像回程 p[i]≡p[50-i]）→ 胶囊 SDF 光栅化 + 漫反射光照 + 地面软阴影 → 固定 256 色调色板量化 → 自写 LZW 编码 GIF |
| 文件 | `tools/content/3d/{engine,encode-gif,gif-decode}.mjs`（全自写零外部依赖）+ `3d/poses.json`（姿势表） |
| 生成 | `node tools/content/build-exercise-gifs-3d.mjs [--only id1,id2] [--dry-run]` |
| 输出 | `test_run/showcase-gifs-3d/`（默认；`--out` 白名单护栏同上，仅 test_run/ 下） |
| 体积 | 首版 3 动作实测 56–62 KB/个（白底可压缩性好，预算 <1.5MB/个） |
| 许可 | 全自建（渲染/编码/解码代码均本项目自写），无第三方素材与库依赖 |
| 状态 | 探针期：首版 3 动作（深蹲/俯卧撑/硬拉）已产出，**风格由用户目检拍板**后再批量扩充至 119 动作（姿势表结构已定，批量 = 补 poses.json 条目） |

## 二、应用图标与矢量图形

| 资源 | 来源 | 授权 |
|---|---|---|
| `rawfile/fittracker-logo-ring.svg`、`pencil-*.svg`（除下列两族外，自绘） | 本项目自绘 | ✅ Apache-2.0（同仓库） |
| `rawfile/pencil-lucide-*.svg`（9 个） | [Lucide](https://lucide.dev) | ✅ ISC |
| `rawfile/pencil-tab-*.svg` 中的 `home` / `plan` / `review` / `profile` 四枚（不含自绘的 `pencil-tab-workout.svg`） | [Material Icons](https://fonts.google.com/icons) `filled/*` | ✅ Apache-2.0（Copyright 2014 Google Inc.） |
| `rawfile/pencil-social-wechat.svg` / `pencil-social-qq.svg` / `pencil-social-huawei.svg` | 各品牌官方标识 | ✅ 指示性使用（商标归权利人，见 THIRD-PARTY-NOTICES.md 第五节） |
| Android App Icon（mipmap 各密度） | 本项目自绘 | ✅ Apache-2.0 |
| HarmonyOS App Icon（`AppScope/resources/base/media/`） | 本项目自绘 | ✅ Apache-2.0 |
| `site\assets\img\logo-ring.svg`（官网站点副本） | 派生自 `rawfile/fittracker-logo-ring.svg` | ✅ Apache-2.0 |

## 三、设计过程资产（2026-10-28 已移出主仓）

`design/` 目录共 111 个文件 / 6.6 MB，已整体移出到同级目录 `FitTracker-design/`，
并从主仓 `.gitignore` 排除。原因：

1. 其中的 `06_prototype_redraw/src/assets/opengym-ref/` 是**第三方参考实现的资源副本**
   （`demo-index.js/css`、`body-paths.js`、`stats.png`），版权不属于本项目；
2. 其余为设计过程产物（原型重绘、规格提取、核对记录），不构成对外交付物。

随之一并移出的设计工作流文档：`docs/prototype/opendesign-1to1-rules.md`、
`docs/prototype/ui-analysis-and-beautify-prompt.md`、`docs/ui/ui-final-acceptance-runbook.md`。

**依赖 `design/` 的工具会静默失效或整体跳过**，属预期：

- `apps/harmony/tools/check-auth-spacing.mjs` 及其测试（design 缺失时自动 skip）；
- `collect-screens.ps1`、`restore-accept.ps1`、`probe-css-metrics.py`、`spec-bounds-diff.py`；
- `apps/android/tools/` 下的 `render-prototype.mjs`、`proto-text.mjs`、`accept-screen.py` 等。

需要这些能力时，把 `FitTracker-design/` 放回 `design/` 即可恢复。

成品界面截图保留在主仓 `docs/screenshots/`（7 张，来源为设备实测，非设计稿）。
官网站点里的 `site/assets/img/*.jpg` 是这 7 张截图的同源副本，由 `tools/build-site.mjs` 从
`docs/screenshots/` 同步生成，不要单独编辑站点副本。

## 四、法律文本

`rawfile/legal/` 与 `apps/android/app/src/main/assets/legal/` 下的隐私政策为用户协议文本，由本项目自行编写。
其中联系邮箱为维护者个人邮箱，公开发布前请确认是否替换为专用邮箱。

## 五、更新规则

新增任何非代码资源时，**同一次提交**内必须在上表加入一行并填写来源与授权。
判定标准：能指出权利人或明确的开放许可（CC0 / Unlicense / CC-BY / Apache / MIT / OFL / ISC）。
"从网上找的""从某数据集拿的"都不构成授权依据——必须能追到权利人本人或其授权渠道。
