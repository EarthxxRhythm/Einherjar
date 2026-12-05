# 测试环境规范

> **层级**：L2 展开
> **最后核对**：2026-11-01
> **上位文档**：`AGENTS.md`（冲突以 L1 为准）
> **状态**：现行（2026-11-07 鸿蒙补测：release signed HAP 装机启动已验证落到首页；ohosTest 全量 398 例实跑 Pass 397 / Failure 1——唯一失败 `ContentRepository::resolveByName` 系内容库 nameEn `Push Up` 与断言 `Push-Up` 的口径冲突，属既有缺陷——详见「本文的验证边界」鸿蒙段。2026-11-01 安卓补测：应用内启动已验证落到登录页；instrumented 断言已修绿——`setCurrentState` 主线程崩溃已修、`am instrument` 报 OK 2 tests，但 gradle `connectedDebugAndroidTest` 仍因 instrumentation 进程退出码 -1 判 FAILED，遗留待查——见「安卓：MuMu 模拟器」与「本文的验证边界」）
> **路径基准**：命令中 `tools\…` 相对 `apps\harmony\`；`gradlew` 相对 `apps\android\`
> **适用端**：双端

## 为什么需要这份文档

验证环境此前只存在于个人记忆里：

- 鸿蒙模拟器命令只有一行书面记录（`docs\ui\ui-final-acceptance-runbook.md:13`），而那份文档自己标了「工具链已失效」
- **MuMu 模拟器全库零命中**——安卓端怎么连、怎么取图、端口是什么，没有任何记录

结果是每次验证都要重新摸索，或者干脆跳过设备侧只做编译。

## 鸿蒙：DevEco 模拟器

```bash
devecocli emulator start "<name>"    # 模拟器名，如 "Pura 90"
devecocli run                        # 安装并启动当前构建产物
hdc shell snapshot_display -f /data/local/tmp/x.jpeg  # 取图（远端固件只认 .jpeg；`devecocli ui screenshot` 未取证，勿用）
```

**证据**：`docs\ui\ui-final-acceptance-runbook.md:13`、`docs\release\gongan-beian-form.md:84`（`devecocli emulator start "Pura 90"`）。

**取图口径（2026-11-01 收口）**：`devecocli ui screenshot` 在本仓库验证链里**没有取证记录**，不要照抄。现行取图是
`hdc shell snapshot_display -f <remote>.jpeg` + `hdc file recv <remote> <local>`——**远端固件只接受 `.jpeg` 后缀**
（先例：`tools\visual-diff\capture-screenshot.ps1` 顶部 Flow 注释、`tools\collect-screens.ps1:72`）。
本地要 `.png` 须显式转换（PowerShell 无原生 PNG 编码器，见同一脚本 Flow 注释第 3 条）；不转换就按 `.jpeg` 落盘并校验 JPEG 魔数。

**装 HAP**（已启动模拟器、`hdc` 可连时）：

```bash
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
```

**脚本化入口**（`apps\harmony` 下，本仓库新增；与安卓段 `android-device.mjs` 同构）：

```bash
node tools/harmony-device.mjs check                      # hdc 目标发现 + 就绪断言（无目标 → 退出码 1 + NO_TARGETS）
node tools/harmony-device.mjs start --name "Pura 90"     # 起模拟器并等 boot（约 50–60s），起+用须同一次调用
node tools/harmony-device.mjs install                    # 探测 unsigned→signed 候选 HAP，再 hdc install -r
node tools/harmony-device.mjs launch                     # aa start 启动应用；命中锁屏尝试解锁并重试一次（解锁手段见 unlock 行；--no-unlock 关闭）
node tools/harmony-device.mjs unlock                     # 只解锁（实现以探针 B 取证结论定稿；取证完成前不承诺具体手段）
node tools/harmony-device.mjs shoot --out test_run/x.jpeg # hdc shell snapshot_display -f <remote>.jpeg + hdc file recv + JPEG|PNG 魔数校验
node tools/harmony-device.mjs test                       # 转发 ohos-test.ps1（等价 device-smoke 的 --harmony-test）

# 一条命令全链路（起模拟器 → 装 → 启动 → 解锁 → 截图）：
node tools/device-smoke.mjs --harmony-start "Pura 90" --harmony-install
```

失败时统一以退出码 1 + `❌ <CODE>: <消息>` 收尾，不抛泛化错误（`HDC_NOT_FOUND` / `DEVECOCLI_NOT_FOUND` /
`NO_TARGETS` / `EMULATOR_START_FAILED` / `HAP_NOT_FOUND` / `INSTALL_FAILED` / `LAUNCH_FAILED` /
`SCREEN_LOCKED` / `SCREENSHOT_FAILED`）。`INSTALL_FAILED` 命中 `9568332` 时附加「设备上已装 signed 包」的指引。

⚠️ **`start` 之后的使用动作必须落在同一次 shell 调用内**：模拟器随启动它的进程树一起被回收（见下「已知坑」
的推论陷阱），单独一次调用 `start`、再另起一次调用 `launch` 一定拿不到设备。所以全链路请直接用上面那条
`device-smoke --harmony-start ...`——它在同一次调用内完成「起 → 装 → 启动 → 解锁 → 截图」。

**已知坑**：

- 同时产出 signed / unsigned 两个 HAP。设备上已装 signed 包时再装 unsigned 会以 `code:9568332` 失败——`tools\ohos-test.ps1` 须显式传 `-DefaultHapPath` / `-TestHapPath` 指向 `entry-default-signed.hap` / `entry-ohosTest-signed.hap`
- 跑 ohosTest 前先 `hdc shell aa force-stop <bundle>`。应用进程遗留会导致 `TestAbility onDestroy unexpectedly`（0 用例）——实测对比：`test_run/ohosTest/20261001-011300-p20792`（-2）vs `20261001-011336-p17048`（233/233）
- 不要裸跑 `hvigorw`：历史挂起 17min 无产出，终止后 hvigor daemon 残留 `ESRCH` 坏状态
- **模拟器的存活绑定于「启动它的那个终端会话」（2026-10-27 实测；曾误判为内存 OOM，已推翻）**
  - 现象：由一次性 shell（agent 单次调用、CI step、`run_in_background` job）启动的模拟器，
    在该 shell 结束时随进程树被回收——`hdc` 从 `Connected` 转 `Offline`，进程消失。
  - **误判过程（留档避免重复）**：当时观察到物理内存被压到 ~900MB、`Log\crash_server.log`
    反复记 `memory is low, freeMem: 1561`，据此判为 OOM 并把 `hw.ramSize` 从 4096 改到 2048。
  - **推翻证据**：`pagefile.sys` 已分配 24GB、`Commit Limit 40.5GB`、实际提交仅 14GB，
    虚拟内存余量 26GB；且 `hw.ramSize=4096` 与 `2048` 在同样的持久 shell 内**都连续 90s 稳定**
    （`hdc` 保持 `127.0.0.1:5555 Connected`、procs=2），证明 ramSize 不是变量。
    `hw.ramSize` 已还原为 4096（备份 `hardware-qemu.ini.bak-ram4096-*` 仅用于对照，可删）。
  - **正确做法（两条都实测可行，2026-10-27）**：
    1. **起 + 用放同一次 shell 调用内**（agent / CI 首选）：`devecocli emulator start "Pura 90"`
       前台执行约 54–65s 后返回 `Emulator "Pura 90" started successfully.`（exit 0），
       同一次调用内接着跑 `device-smoke` / `hdc install` / 截图**全部成功**；
       **调用一结束即转 `Offline`**（三次实测一致）。
    2. 人工长驻：在**持久终端**里执行并保持该终端不关。
  - **推论陷阱（留档避免重复）**：由上面这条**不能**推出「必须由人手动启动」。
    曾有判断据此把启动责任推给用户；实测证明 agent 在同一次调用内起 + 用完全可行——
    真正的边界是「**跨调用复用设备**」，不是「agent 能否启动」。
  - 另一条独立坑：`devecocli emulator start` 若在自身超时内没在 `hdc list targets` 看到目标，
    会打印 `... did not appear in hdc list targets within the timeout` 后退出，模拟器随之被带走。
    boot 需约 50–60s（`Log\Emulator.log` 的 `Guest OS Boot Completed!!`），慢机器上容易撞上这个超时。
- **首次启动要等 boot 完成**：`Guest OS Boot Completed!!`（`Log\Emulator.log`）之后 `hdc` 才稳定；
  在此之前会看到 `TCP Offline` / 短暂的 `Connected→Offline` 抖动，单次采样会误判为"没起来"。

## 安卓：MuMu 模拟器

> **2026-10-27 实测（本机，MuMu 15.0）**：
>
> - 安装根目录 `D:\Program Files\Netease\MuMu`（**不在 C 盘**；另有 C/E 盘候选，脚本三盘都探）
> - 实例目录 `vms\MuMuPlayer-15.0-0`，CLI 视角 index `0`，名称「MuMu安卓设备」，Android 15.0
> - **adb 端口写在实例配置里**：`vms\MuMuPlayer-15.0-0\configs\vm_config.json` 的
>   `vm.nat.port_forward.adb.host_port` = `16384`。**这是端口的事实源，不必去设置页抄**
> - 官方 CLI：`nx_main\mumu-cli.exe`，支持 `info` / `control launch|shutdown` / `control app install|launch|close|info` / `setting`
> - ⚠️ **参数顺序坑（2026-10-27 二次实测纠正了首轮的误判）**：`control launch --vmindex 0`
>   是**错的**——`--vmindex` 属于 `control` 而不属于 `launch`，写在后面对 `launch` 无效，
>   命令仍返回 `{"errcode": 0}`，但什么都没启动。**正确写法：`control --vmindex 0 launch`**。
>   改对后实例正常开机：`is_process_started: true`、16384 端口监听、
>   `adb connect 127.0.0.1:16384` 后 `adb devices` 出现 `device`，
>   `node tools/android-device.mjs check` 报 `Android 15 / ABI x86_64 / 判定为模拟器 ✅`。
>   仍然成立的是：**launch 的返回码不是就绪信号**，就绪判据只能是端口监听 + `adb devices` 出现 `device`。
> - **2026-10-27 实测已连通**：`mumu-cli control --vmindex 0 launch` 返回 `errcode 0` 后
>   `16384` 进入 `LISTENING`（`MuMuNxDevice.exe`，约 1.5GB 常驻），
>   `adb connect 127.0.0.1:16384` → `adb devices` 出现 `device`；
>   `node tools/device-smoke.mjs` 判 **PASS**（Android 15 / ABI x86_64 / model 22041211A）。
>   与鸿蒙不同：**MuMu 实例独立存活，跨 shell 不受影响**，起一次可反复复用。
> - 附带实测：`mumu-cli info` 单独调用报 `errcode -21 Missing param <vmindex>`，需写 `info --vmindex 0`。

> **2026-11-01 实测（本机，MuMu 15.0 / Android 15 / x86_64 / model `22041211A`）**：
>
> - **生命周期定性：跨 shell 独立存活（本次新证据确认，与鸿蒙模拟器相反）**——
>   `MuMuNxDevice` 进程启动于 `14:36:08`，至 `17:02` 仍在线（存活 2h26m）；其间被至少 4 次
>   **互相独立**的 shell 调用复用（`check` / 构建安装 / `am start` + 截图 / `connectedDebugAndroidTest`），
>   `adb devices` 始终为 `127.0.0.1:16384\tdevice`。
>   ⇒ 与鸿蒙「起 + 用必须同一次调用」不同：MuMu **起一次可跨调用反复复用**，
>   不需要把启动与使用合并进同一条命令。
> - **就绪判据只有两条**：① `16384` 端口 `LISTENING`（`MuMuNxDevice.exe` 常驻）；
>   ② `adb devices` 出现 `127.0.0.1:16384\tdevice`。
>   `mumu-cli ... launch` 的 `errcode: 0` 与 `am start -W` 的返回**都不是**就绪信号。
> - **应用启动命令口径（实测通过，先取证再启动）**：
>
>   ```bash
>   adb -s 127.0.0.1:16384 shell cmd package resolve-activity --brief com.earthrhythm.fittracker
>   # → com.earthrhythm.fittracker/com.fittracker.app.MainActivity
>   adb -s 127.0.0.1:16384 shell am start -W -n com.earthrhythm.fittracker/com.fittracker.app.MainActivity
>   # → Status: ok / Activity: com.earthrhythm.fittracker/com.fittracker.app.MainActivity
>   ```
>
>   ⚠️ 组件名两侧是**不同命名空间**：`/` 前是 applicationId `com.earthrhythm.fittracker`，
>   `/` 后是 namespace 下的类全名 `com.fittracker.app.MainActivity`。
>   按 applicationId 拼相对名（`com.earthrhythm.fittracker/MainActivity`）会启动失败。
> - **应用内启动已验证（2026-11-01）**：`am start` 后 `uiautomator dump` 取到登录页完整文案
>   （「欢迎回来」「手机号」「验证码」「我已阅读并同意」「《隐私政策》/《用户协议》」），
>   ⇒ 未登录态的分流正确落在登录页，不再是「截图停在桌面/锁屏」。
> - **新证据路径**：`test_run\android-e2e\`（`app-ui.png` 应用内登录页截图 135,404 字节、
>   `ui-dump.xml` 登录页 UI 层级 package=`com.earthrhythm.fittracker`、`assemble.log` 记 `BUILD SUCCESSFUL in 26s`）；
>   instrumented 回执见下节「androidTest 实跑」。

**连接步骤**（端口以实例配置为准，不要照抄任何默认值）：

1. 启动实例：`"<MuMuHome>\nx_main\mumu-cli.exe" control --vmindex 0 launch`（参数顺序见上），或经多开器界面启动；确认实例进入桌面（launch 返回码不是就绪信号）
2. 脚本会自动从 `vm_config.json` 读端口；也可手动 `adb connect 127.0.0.1:<端口>`
3. `adb devices` 应出现一行 `<ip>:<port>\tdevice`（不是 `offline`）

**脚本化入口**（`apps\android` 下，本仓库新增）：

```bash
node tools/android-device.mjs check --emulator   # 发现 + 就绪断言 + 打印版本/ABI/是否模拟器（--emulator 防真机假账）
node tools/android-device.mjs install --emulator # 安装 debug APK（需先 assembleDebug）
node tools/android-device.mjs launch --emulator  # am start -W 启动应用（组件名走 resolve-activity，双命名空间已处理）
node tools/android-device.mjs shoot --emulator --out test_run/x.png
node tools/android-device.mjs test --class <FQCN>   # connectedDebugAndroidTest（自动 ANDROID_SERIAL 钉模拟器）
```

⚠️ 真机在插时**必须带 `--emulator`**：不带时 ensureTarget 会短路到真机，APK 装到真机、截图截真机。
`test` 子命令默认强制模拟器并注入 `ANDROID_SERIAL`（实测教训：未限设备时 connectedDebugAndroidTest 同时跑了真机 PKB110 与 MuMu）。

失败时统一以退出码 1 + 指名原因的 `❌ <CODE>: <消息>` 收尾（`NO_TARGETS` /
`MUMU_NOT_REACHABLE` / `INSTALL_FAILED` 等），不抛泛化错误。

**构建与安装**（`apps\android` 下）：

```bash
./gradlew :app:assembleDebug          # 产物 app/build/outputs/apk/debug/app-debug.apk
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

**取图**：

```bash
adb exec-out screencap -p > <out>.png
```

**androidTest 实跑（2026-11-01 同日两轮：RED→断言 GREEN，gradle 判定遗留 -1）**：

- **首轮 RED（修复前）**：`AppStartsSmokeTest` 2 例 2 失败，同为
  `java.lang.IllegalStateException: Method setCurrentState must be called on the main thread`
  （栈：`SplashScreen.kt:76` 导航 → `FtNavHost.kt:54` navigate → popUpTo → `LifecycleRegistry.setCurrentState`）——
  根因：instrumented 环境下 Compose UI test 的 `FrameDeferringContinuationInterceptor` 把
  `LaunchedEffect` 协程 resume 移出主线程，导航 pop 在非主线程触发。
- **修复**：`SplashScreen.kt` 启动分流导航包 `withContext(Dispatchers.Main)`（真机与模拟器同款崩溃，双端修复同一处）。
- **复测 GREEN**：`am instrument -w -e class com.fittracker.app.AppStartsSmokeTest` 输出 `OK (2 tests)`；
  XML `TEST-22041211A - 15.xml` 记 `tests=2 failures=0 errors=0`。
- **遗留（未解决，待查）**：instrumentation 进程退出码 `-1`（`INSTRUMENTATION_CODE: -1`，无 FATAL、VM exit 0），
  导致 `gradlew connectedDebugAndroidTest` 仍判 BUILD FAILED（`test-result-exit-code.txt`=1），
  因此 `node tools/android-device.mjs test` 目前会报 `INSTRUMENTED_FAILED` 尽管断言全绿。
  验证「断言是否绿」请直跑 `am instrument`（见上），不要以 gradle 退出码为准。
- **证据**：`apps\test_run\android-e2e\`（`instrumented-r2.log` RED 轮 / `instrumented-r3.log` GREEN 轮 / `app-launch.png` 134,127 字节 / `assemble.log` BUILD SUCCESSFUL 15s）。

**已知**：`apps\android\app\build.gradle.kts` 里 `testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"`，注释提到「Compose 语义动作在 app 进程内派发，不依赖系统触摸注入（ColorOS 会静默丢弃 `adb input tap`）」——设备侧交互走 Compose 语义断言，不要依赖 `adb input tap`。

| 实例名（目录） | CLI index | adb 端口 | 端口来源 | 连通性 |
|---|---|---|---|---|
| `MuMuPlayer-15.0-0` | `0` | `16384` | `configs\vm_config.json` → `vm.nat.port_forward.adb.host_port`（2026-10-27 读得） | ✅ **已连通**（2026-10-27 实测）：`adb connect 127.0.0.1:16384` → `device`；device-smoke 判 **PASS**，截图 `apps\android\test_run\device-smoke-1793100496980.png`（1,406,502 字节）；2026-11-01 同一实例连续存活 >2h 且被多次独立 shell 调用复用 |

> 端口一栏是**配置值**（读 `vm_config.json`），连通性一栏是**实测值**（以 `adb devices` 出现 `device` 为准）。换机或换实例后两栏都要重测——不要照抄本行。

## 构建命令

| 端 | debug 构建 | 产物路径 | cwd |
|---|---|---|---|
| 鸿蒙 | `devecocli build --product default` | `apps\harmony\entry\build\default\outputs\default\entry-default-signed.hap` | `apps\harmony` |
| 安卓 | `.\gradlew :app:assembleDebug` | `apps\android\app\build\outputs\apk\debug\` | `apps\android` |

**鸿蒙测试包**：`devecocli build --modules entry@ohosTest --product default`（约 1min），产物 `entry\build\default\outputs\ohosTest\entry-ohosTest-unsigned.hap`。

## 一条命令跑双端

```bash
node tools/device-smoke.mjs
```

两端依次检查，产出 `test_run\device-smoke-summary.md`。每端三态：**PASS / FAIL / SKIP**。

**SKIP 不等于 PASS**：设备没启动时该端标 SKIP 并在摘要里写明原因与下一步；退出码不因此变 1（未启动是环境状态不是代码缺陷），但摘要显式写「不计为通过」，避免"没验"被读成"验过了"。

可选参数：`--android-install`（安卓额外构建并安装 debug APK）、`--android-launch`（安卓只启动 + 截图）、
`--harmony-start <模拟器名>`（先起鸿蒙模拟器再继续后续动作）、`--harmony-install`（鸿蒙额外装 HAP + 启动 + 截图）、
`--harmony-launch`（鸿蒙只启动 + 截图，HAP 已装）、`--harmony-test`（鸿蒙额外跑 `ohos-test.ps1`）、
`--harmony-wait <秒>`（无设备时的轮询上限，默认 60——小于 boot 时间必然误报）。

> **「起 + 用同一调用」是鸿蒙端的硬约束**：模拟器的存活绑定于启动它的那个进程树（见上文「模拟器的存活绑定」），
> 跨调用复用一定得到 `SKIP`。因此 `--harmony-start` 不是可选项而是正常形态：它把 `devecocli emulator start`
> 与随后的 `check` / `--harmony-install` / `--harmony-launch` / 截图**放进同一次调用**。
> 不带 `--harmony-start` 时脚本只轮询已有目标——只有模拟器已在同一进程链内、或人工在持久终端里长驻时才可能命中。
>
> `--harmony-test` 会以脚本默认的 **unsigned** 包路径调用 `ohos-test.ps1`；设备上已装 signed 包时会撞 `code:9568332`，此时应绕开该开关、直接调 `ohos-test.ps1` 并显式传 `-DefaultHapPath` / `-TestHapPath` 指向 signed 包。
>
> `--harmony-test` 的 PASS 判据**独立于**「应用内启动」：它只代表 `ohos-test.ps1` 退出码为 0（ohosTest 用例通过），
> 不包含 `launch`/`shoot` 与界面判读——不要把「`ohosTest` 绿」读成「应用启动已验证」。

## 什么时候必须上设备

**必须**：

- 启动分流（未登录 → 登录页 / 已登录 → 主壳）
- 登录注册全流程
- 训练主链路（预览 → 执行 → 完成摘要）
- 云同步上下行
- 视觉还原核对（像素级）

**不需要**：

- 纯文档、纯脚本、纯注释改动
- 仅类型/接口重命名且已有单测覆盖

## 双端验证的最低要求

改动涉及用户可见行为时，**两端都要在模拟器上跑一遍**。只做一端的必须在交付报告写「仅 \<端\> 验证：原因」，不得静默略过。

## 本文的验证边界

- **鸿蒙段（2026-10-27 实测）**：模拟器清单 `devecocli emulator list` 本机 8 台（含 `Pura 90`）。`devecocli emulator start "Pura 90"` 前台 54–65s 返回 `started successfully`，`hdc list targets -v` 得 `127.0.0.1:5555` / `5557` `TCP Connected`；signed HAP 安装成功（`install bundle successfully`），截图 `apps\harmony\test_run\harmony-smoke\smoke.png`（1,300,321 字节）。
  ⚠️ 该截图是**锁屏界面**——只证明模拟器在跑，**未证明应用已启动**。
- **安卓段（2026-10-27 实测）**：发现链路脚本化并单测覆盖（`apps\android\tools\android-device.test.mjs` 23 例，实测 **23/23 pass**（2026-11-01 复测；10-27 时为 16 例））；设备连通性**已通过**——MuMu 实例开机、`adb connect 127.0.0.1:16384` 后 `adb devices` 出现 `device`，`device-smoke` 判 PASS 并落截图。
- **安卓段（2026-11-01 补测）**：应用内启动**已验证**（`am start` 后前台焦点=`com.earthrhythm.fittracker/MainActivity`，截图 `apps\test_run\android-e2e\app-launch.png`）；instrumented 断言**已修绿**（`am instrument` OK 2 tests / XML failures=0），但 gradle `connectedDebugAndroidTest` 因 instrumentation 退出码 -1 仍 FAILED（**遗留待查**，见「androidTest 实跑」节）。
- **跨端**：`node tools\device-smoke.mjs` 2026-10-27 跑出双端 **PASS**，摘要 `test_run\device-smoke-summary.md`。
- **鸿蒙「应用内启动」的判读口径（2026-11-07 实测：已达成）**：判为「已在应用内启动」须同时满足
  ① 截图或 UI 树（`devecocli ui layout --format json` 或 `hdc shell uitest dumpLayout -p <remote>`；两条原语在仓库各有先例——
     `tools\scroll-assert.py` / `tools\workout-chain-smoke.ps1:89`）命中**应用自家界面**（登录页文案如「欢迎回来」/「手机号」/「验证码」，或主壳底部 tab），且
  ② **不命中**锁屏/桌面特征（锁屏样式页、桌面图标网格）。
  ⚠️ 两条判读原语都**未在「解锁后的应用前台」这一场景取证**。若二者在该场景均不可用或返回不可解析内容，
  本条判读降级为「截图留档 + 人工判读」，显式标注「UI 判读未自动化」——**不得**据此判 PASS。
  特征集未校准前一律返回 `unknown`（fail-closed），`unknown` 绝不进入 PASS 分支。
  ⇒ 「有截图文件」「模拟器在跑」「`aa start` 返回 ok」**三者单独都不构成证据**——画面停在锁屏或桌面一律判未验证。
  当前最新证据仍是 `apps\harmony\test_run\harmony-smoke\smoke.png`（**画面停在锁屏**），故鸿蒙应用内启动**仍为未验证**。
  闭合方式：脚本化入口（`harmony-device.mjs launch` 含锁屏检测 + 解锁重试（解锁手段取证中）+ `shoot`）落地后重跑，把新截图路径写进本节，才可移出下面的「仍未验证」清单。
  **2026-11-07 闭合**：release signed HAP（42,524,976 B）经 `hdc install -r` 安装成功（`install bundle successfully.`，HarmonyOS 强制验签，此回执同时证明签名真实有效而非 skip-sign），`aa start -a EntryAbility -b com.earthrhythm.fittracker` 返回 `start ability successfully.`，截图 `apps\harmony\test_run\harmony-release\release-launch2.jpeg`（167,909 字节）命中首页自有文案（「晚上好，专注训练」/「今日训练」/「本周进度」/「开始训练」）且不含锁屏或桌面特征 → 判为已在应用内启动。
  ⚠ 实测踩坑：boot 完成、`hdc list targets` 已显示 Connected 后仅等 6s 就调 `aa start` 会失败并提示「检查开发者模式」，等 15s 后同一命令正常返回——脚本化的固定等待应 ≥15s，且以 `aa start` 的返回文案为准而非仅看设备 Connected。
- **仍未验证（不得称为已验）**：release 包上的持久化 round-trip（§10.1 于 2026-09-13 在旧包上验过，本次未重做）、`main_pages.json` 各注册页面遍历、训练流（preview → active → complete）、备份导入导出、instrumentation 退出码 -1 的根因。
- **2026-11-07 部分闭合（口径更正）**：`ohos-test.ps1` 已端到端跑通，但首批批次 `20261107-005804-p32812` 是 **`status: failed`，Tests run: 398 / Pass: 397 / Failure: 1 / Error: 0——含 1 例失败，未绿**，不得记为已通过；同轮后续批次 `20261107-011243-p33020` 是 `status: passed`，398 / 398 / 0 / 0，全量绿确实可达。鸿蒙应用内启动见上一条闭合记录。
- **ohosTest 结论必须绑定批次与 sha**：全量绿可复现（`20261107-011243-p33020` 398/398，`20261031-000342-p29380` 373/373），但**不是默认状态**——历史上失败数在 1–15 之间波动（`head-baseline-2feb7e8` 16/9/7、`20261028-023957-p18668` 353/346/7、`first-workout` 416/399/15/2），小套件亦有 23/14/9。所以任何“跑过了”必须同时给出批次目录与它构建的 sha，跨批次复用不成立。更关键：`ohos-test.ps1` 在 `status: failed` 时**仍返回 result code 0**，**不得以退出码判定通过**，只能读 summary 的 status 与计数。
- **测试结论必须给三个数：预期总数 / 实际跑数 / 失败数**（2026-12-05 起）：只给实际跑数或只给失败数，记“证据不足”。
  反面实例：批次 `20261205-203739-p22944` 的 summary 是 `status: failed · tests run: 177`，日志末尾 `TestFinished-ResultCode: -1 / App died`（崩在 `SystemBackupBridgeService` 附近，178/443 处）；同参数重跑即完整跑完（443 例），未重现。**如果只看“跑过一次”或只看失败数，这批会被当成一次完整执行。**
  这是第五种假绿：前四类（旧 HAP / C: 联结路径 / `ohos-test.ps1` 失败回 0 / sink 未接线）是“结果错或条件不满足”，这一类是**范围静默缩小**——入口不同，成因也不同。
  已知不稳定线索（未归因、未复现）：同一棵树、同一参数下设备侧偶发 `App died`，位置集中在备份相关用例附近；重跑即通过。
- **多设备环境必须显式 `-DeviceId`，否则 `tests run: 0` 会被当成通过**（2026-12-05）：同时开着 Narrow320 + Pura 90 时，`ohos-test.ps1` 未指定设备会选中无目标设备的实例，产出 `status: failed · device id: (空) · tests run: 0 · failure: 0`——批次目录、summary、退出码一应俱全，**但一条测试都没跑**。这是第六种假绿，也是目前最接近“无数据”的一种。
  操作性要求：多设备环境跑 ohosTest 必须 `-DeviceId 127.0.0.1:5555`（其余设备停掉），且 `tests run: 0` **一律判未执行，不得当通过**。
- **门禁不得再出「零输出 + exit 0」**（2026-12-05）：仓库里 16 个门禁脚本原先都用
  `resolve(argv[1]) === resolve(fileURLToPath(import.meta.url))` 判定「是否直接运行」。这个比较只比字符串，
  经 C: 目录联结 / `subst` 盘 / 大小写不同的路径调用时判 false → `main()` 不跑 →
  **零字节输出 + exit 0**，CI 当成通过而实际一条检查都没跑。
  现已改为 `tools/gate-cli.mjs` 的 `isDirectRun`：两侧都取 `realpathSync.native` 再比。
  同时 `check-gates.mjs` 不再 fail-fast（每道门禁都跑完再汇总），并且对「本该有输出却零输出」的步骤
  直接判红（`git diff --check` 这类成功后本就静默的步骤显式标 `quietOnSuccess`）。
  变异证据：`tools/gate-cli.test.mjs` 用**目录联结**与 **subst 盘**真实复现「经联结调用」，
  断言「不得零字节输出，且必须有可解析计数行或非零退出」；另有实测三变体（真实路径 / C: 目录联结 /
  subst 盘 / 大小写变体）跑同一道门禁，四种路径下**输出字节数完全相同（706 B）、退出码均为 0**。
  两种 cwd（仓库根 / `apps/harmony`）下输出也逐字节一致（1044 B）。
  可解析计数行（`[gate] <name> ok=N fail=M warn=N`）现已覆盖 **11/11 道门禁**，`check-gates` 顶层固定输出
  12 行（11 道 + 汇总 `[gate] gates ok=11 fail=0`），不再出现「未输出计数行/仅凭 exit 0」这类过渡标记。
  **每一道的计数单位都写在该步骤定义上方**，因为 ok=N 的 N 如果没人看得懂，这个数就只是噪音：

  | 门禁 | ok=N 的含义 |
  |---|---|
  | content build | 生成的动作条目数 |
  | main page check | 通过 `@Entry` 校验的注册页数 |
  | git whitespace/style | **1 = 全仓一次行尾空白检查**；fail = 真正的问题行数；**warn = CRLF 归一化提示行数**（不是缺陷，但保留为信号——过滤掉等于删信号） |
  | doc dead-refs | 核过的路径断言条数 |
  | web css vars / spec registry / glossary / code rules | **1 = 一次整体判定**（内部不枚举条目） |
  | knowledge base | 通过一致性检查的文档份数 |
  | dual-platform parity | 逐项比对条目数之和（21 对等 + 3 豁免 + 18 屏目录 + 6 服务端事件 + 6 契约事件 + 4 政策文本 + 8 渠道映射 + 4 首练卡 id + 5 头像色键 = 75） |
  | content gif regression | `node --test` 的 pass 数 |

  **汇总行由子行派生，而不是独立算一遍**：`check-gates` 先收集每步的执行结果数组，子行与
  `[gate] gates ...` 汇总读同一个数组（`reduce`）——两套独立计算就有两套出错的可能，历史上真出过
  「子行 `fail=11` / 汇总 `fail=0`」。剩下的 `checkCountConsistency` 只做**数据完整性**断言：
  某条记录自称 `fail>0` 而它自己的退出码是 0（数据本身在说谎）。
  **计数行与退出码必须互相校验**：步骤自称 `fail>0` 却 `exit 0`，`check-gates` 判为门禁失败
  （`checkCountConsistency`）。今天的实况是“假报 11”（`git diff --check` 的 CRLF `warning:` 被计成失败），
  本身不可怕；可怕的是反过来——真 11 处问题却被汇总算成通过，两条数据互不校验时没人拦得住。
  **第七种假绿：范围静默缩小，且发生在门禁内部**。实例：`git diff --check` 原先跟随 cwd，
  在 `apps/harmony` 下跑时只扫了鸿蒙子树，把“全仓行尾空白”悄悄缩成“子树行尾空白”——
  门禁仍然是绿的，因为它测的东西已经比宣称的小了一圈。修法是把这一步的 cwd 显式指向仓库根。
  **汇总行的 warn 必须自带来源限定**：`[gate] gates ... warn=10` 会被读成“11 道门禁里都有 warn”，
  于是一个人会去逐个查。汇总行之后固定跟一行 `上面汇总的 warn 只来自：git-whitespace=10（不阻断）`。
  **warn 语义目前只有一种（CRLF 归一化提示），明确不推广**：推广的代价不是代码，而是每道门禁都要
  被逼着回答“我的 warn 是什么”——在“红要改、warn 不用改”的压力下，人会把拿不准的东西往 warn 里塞，
  warn 就变成合法的缓冲区。第二例必须是“有信号但确实不阻断”，不能是“不敢报红”。
  `git whitespace` 的计数由 `check-gates` 按声明单位给出（`countFrom`）：`git diff --check` 成功时
  本就零输出，无法自己打计数行；把它的 **CRLF `warning:` 噪音**计成失败会让这道门禁永远红，故显式过滤。
  **工作目录无关**：`check-gates` 启动时切到自身所在的 `apps/harmony`，从仓库根调用与在工程根
  调用结果一致（此前从仓库根跑会得到 10 条「Cannot find module」的**假红**——看着红但不是，
  会浪费半天去查一个不存在的回归）；`git diff --check` 仍显式在仓库根执行，不会被缩成子树。
- **报告里要把「验收能力受限」与「测试失败」分开写**（2026-12-06）：设备/环境不稳时写
  「**验收能力受限**」并附 summary 里的 `device_probe: <命令> -> ok|failed|not-run`，
  **不要写“测试偶尔失败”**——后者会让人去查代码，前者指向环境。`not-run` 是独立状态：
  还没走到探针就中止了，**不等于探针通过**。
- **修布局类缺陷前，先把假设写下来，再用节点坐标证伪或证实**（2026-12-06）：
  窄屏/重叠/截断这类问题的可见现象几乎总有两种以上成因（**叠层** / **内容比视口大** /
  **根本不可滚动**），三种修法完全不同。动手前先写一句「我以为它是 X」，然后
  `devecocli ui layout --format json` 取相关节点的 bounds，看它们是否真的相交、是否被视口边界切掉、
  滑动后坐标是否变化。
  两次实例：首页 320 以为是「差一屏滚动」，实测是**根本没有 `Scroll`**；训练页 320 以为是
  「组行叠在 dock 上」，实测两者 y 区间**完全不相交**（1173..1215 vs 1248..），只是被视口下沿切半行。
  **不写假设就直接改样式，修错地方的概率比修不对更高**——因为样式改动看起来总会“好一点”。
- **设备可用性必须用真实探针判定，不能看 `hdc list targets`**（2026-12-06）：
  `list targets` 说 `Connected` 不等于可用——启动中的模拟器会显示 Connected，随后每条真实命令都报
  `listed but not usable yet ... Offline`。这与「`exit 0` 不等于通过」是同一类错误：
  **廉价的状态行描述的是意图，不是就绪**。`tools/hdc-targets.ps1` 的 `Wait-HdcTargetsReady`
  现在在状态行通过之后，再跑一次 `hdc -t <serial> shell echo __hdc_probe_ok__` 并要求回显标记；
  探针在等待窗口内一直失败就抛错，绝不带着「看起来 Connected」的设备继续跑。
- **`ohos-test.ps1` 默认强制重建；旧 HAP 默认进不了证据链**（2026-12-05）：
  默认行为**不再是**「HAP 在就直接复用」——那正是「旧 HAP 假绿」的入口。现在：
  - 不传参数 = `build: forced`（先重建两份 HAP 再跑）；`-SkipBuild` 保留，但**必须显式传**；
    `-ForceBuild` 变成冗余别名（保留只为不破坏既有调用）。
  - `ohos-test-summary.md` 新增四个**真实文件事实**（不是命令开始时间）：
    `default hap mtime` / `default hap bytes` / `test hap mtime` / `test hap bytes`，外加 `build: forced|skipped`。
    mtime 取 `Get-Item.LastWriteTime`：hvigor 报 up-to-date 时它就是上一次构建的真实时间——
    **不允许用 `Date.now()` 填**，那会把旧产物写成“看起来新鲜”。
  - **两行 hap 路径是绝对路径，另有一行 `hap root:` 给相对前缀**（2026-12-06）：
    `default hap` / `test hap` 锚定 `apps/harmony` 后输出绝对路径，调用方 cwd 不能把“找不到文件”
    伪装成“产物缺失”（这正是 `$DefaultHapPath` 曾经污染 mtime/bytes 的同一根因）；
    同时多写一行 `hap root: entry/build/default/outputs`（相对工程根），让惯于 grep 相对前缀的
    人不断——**这是兼容旧观察习惯的桥，不是回退到相对路径**。
  - **`build: skipped` 的批次不得用于归因**（只能当「跑没跑通」的胶水证据）。要在脚本注释与
    评审里都写死这条，否则下一次有人为了快会专门用 skipped。
  - **报告层规则**：任何带执行结果的报告，第一行附 `build: forced|skipped` + 两份 HAP 的
    mtime/字节数。这两个字段在，“产物新鲜”就从“靠人看时间”变成可核对字段。
- **`ohos-test.ps1` 的退出码必须与 summary 一致**（2026-12-05）：原先 `status: failed` 仍返回 0，
  CI 只看退出码就把红当绿。现在 failed / blocked-* 一律 `exit 1`，passed / check-only `exit 0`；
  判据仍是 summary 的 status 与计数，退出码只做放大器。
- **判“跑的是新代码”看独有输出，不看 mtime / 退出码**（2026-12-05）：`-ForceBuild` 时 hvigor 可能报 `UP-TO-DATE`、HAP mtime 仍是上一次构建的时间，这**不能**当作“跑的是旧包”，也**不能**当作“跑的是新包”。可靠判据是**只有新代码才会产生的输出**——例如本次跑出了 `class=TelemetryService — 4xx 不重试`、`FirstWorkoutPlanService — D5 启用时点` 这两组只存在于新文件的用例，旧包不可能产生它们。
  反过来同样成立：要断言“跑的确实是旧包/旧 sha”，也须给这种结构性证据，而不是引用文件时间。**报告里写“已重跑”时，必须附一条“为什么能确定它跑的是新代码”。**
- **派验证任务前先确认三件事**（2026-12-05）：① 验的是哪个 sha（`git log -1` / `git merge-base --is-ancestor`）；② 命令在当前树能否命中（`-ClassNames` 是否真的匹配到用例）；③ 预期输出长什么样（例：`tests run` 应约等于多少）。
  否则“绿”可能是验了别的东西：修复前的 sha、不命中的过滤、或没跑完的批次。**“让它去验”本身也要先验。**
- **`-ClassNames` 过滤不命中同样产出 `tests run: 0`**（2026-12-05）：`ohos-test.ps1 -ClassNames "<describe 全名>"` 在该 suite 上三次尝试均 0 tests（批次 `20261205-212749-p21556`：`status: failed · tests run: 0 · failure: 0 · result code: 0`）。也就是说 **class 过滤不生效 ≠ 没有失败**。所以：① 不得用 `-ClassNames` 作为通过依据；② 定向验证只能用全量批次 + 在日志里核到目标用例名；③ `tests run: 0` 与“过滤没命中”都要先归因再下结论。
- **判据：一个信号如果比它要证明的那件事“便宜得多”，它就不适合当证明**（2026-12-06）：`list targets` 比“设备真能用”便宜；`exit 0` 比“测试真跑完”便宜；`mtime` 比“包是刚构的”便宜；summary 里字段存在比“那批真跑了”便宜。
  便宜信号总会被拿来顶位，而治法总是同一个形状：**把真信号塞进默认路径，让“快”不再是一个选项**。
- **「信号代替事实」的精确形状：被替代的总是“要花时间等”的那个信号**（2026-12-05）：`list targets` 立等可取，`shell echo` 要等设备真跑起来；`exit 0` 立等可取，真跑完一轮要等；`mtime` 立等可取，“包是刚构的”要等。
  所以这类替换总是发生在“真实信号拿不到”的压力下。**治它的办法不是提醒人别偷懒，而是把慢信号做成脚本里的默认路径**——当天三处修复（默认强制重建、默认设备探针、门禁默认输出计数行）都是这个思路。
- **「跑完」不等于「有证据」：证据是 summary 落盘 + 三个数 + 退出码一致**（2026-12-06）：实例——脚本在日志里输出 `Tests run: 38, Failure: 0` 之后崩在*写 summary* 那一步，于是批次目录里只有 log、没有 `ohos-test-summary.md`，退出码非 0。
  危害：**看日志会以为全过，看目录才发现没证据。** 所以判定顺序固定为：先看 `ohos-test-summary.md` 是否存在且三数齐全，再看退出码是否与 summary 的 status 一致；两者缺一，结论作废。
- **设备可用性必须探针化，不得以 `hdc list targets` 为证**（2026-12-05）：`list targets` 显示 `Connected` 不等于设备可用——实测存在“list 显示 Connected，一跑测试即报 `target is listed but not usable yet … Offline`”的反复抖动（模拟器，重启后仍偶发）。
  要求：跑设备证据前先做一次真实可用性探针（短 `aa start` 或 `hdc shell echo`），成败即判；summary 写 `device_probe: <命令> → ok/failed`。
  报告写法：设备环境不稳时写「**验收能力受限**」并附 `device_probe`，不要写成“测试偶尔失败”——后者会让人去查代码，前者指向环境。
- **`ohos-test.ps1` 不出 `[gate]` 行是故意的，不要“补全”**：它以 `ohos-test-summary.md` 的五个字段（status / tests / pass / failure / error）为唯一真源，再包一层计数行就是造第二个真源，两个真源必然会在某天不一致。
- **旧 HAP 假绿的治本方案（下一阶段，尚未实现）**：目标不是“加个提醒”，而是让旧包**默认不可能**进入证据链。
  1. `ohos-test.ps1` 默认即强制重建（`-ForceBuild` 语义为默认）；
  2. `-SkipBuild` 保留但必须降级：summary 写 `build: skipped`；
  3. summary 无论强制还是跳过，都要写 HAP 的 `mtime` + 字节数——**只要这两个字段在，“产物新鲜”就从“靠人看时间”变成可核对的字段**；
  4. 报告层规则：`build: skipped` 的批次不得用于归因，只能作“跑没跑通”的胶水证据。
- **假绿第七种：校验范围被静默缩小**（2026-12-05）：门禁自身的相对路径跟调用者 cwd，于是“全仓检查”变成了“某个子树检查”。实例：`check-gates` 里的 `git diff --check` 在 `apps/harmony` 下运行时只扫鸿蒙子树，把“全仓行尾空白”悄悄缩成“子树行尾空白”。
  与前六种的区别：前六种都在门禁**外部**（产物、路径、退出码、sink、设备选择、跑完没跑完），这一种发生在门禁**内部**——**校验器自己少看了一半，而它看起来仍在正常工作**，因此更难发现。处置要求：门禁入口 `process.chdir(appRoot)` 脱离 cwd；凡声明“全仓”的检查必须显式指定仓库根。
- **假红（与假绿并列的独立类别）**：工作目录不同导致路径解析失败，门禁报红但代码没问题。
  实例（2026-12-05）：从仓根跑 `node apps/harmony/tools/check-gates.mjs --skip-build` → `[gate] gates ok=1 fail=10`，首条错误是 `Cannot find module '…\FitTracker\tools\content\build-content.mjs'`；从 `apps/harmony` 跑同一道 → `[gate] gates ok=11 fail=0`。
  **为什么单列一类**：假绿会让你带着缺陷上线，假红不会漏问题，但会**消耗人对红的敏感度**——一个动不动就红的环境，真红就没人当回事了。
  处置要求：门禁入口先检工作目录标记（如 `entry/src/main/module.json5` 存在），不在就直接说明“请在 `apps/harmony` 下运行”并退出，不要让 10 条模块找不到冒充 10 条回归。
- 本文档只覆盖模拟器路径，真机路径见各端的 release runbook
