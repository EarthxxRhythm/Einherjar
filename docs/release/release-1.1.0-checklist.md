# 菲特 1.1.0 双端发布检查清单

状态：NEEDS WORK（发布准备，未提审、未对外提交）。版本号双端统一 1.1.0 / 1001000；发布日期待定，见 docs/CHANGELOG.md。

## 0. 版本与文案
- [x] 鸿蒙 AppScope/app.json5：1.1.0 / 1001000
- [x] 安卓 app/build.gradle.kts：1.1.0 / 1001000（2026-12-29 对齐）
- [x] 设置页版本：安卓读 BuildConfig.VERSION_NAME，鸿蒙读应用包 versionName，无硬编码旧版
- [x] CHANGELOG 1.1.0 条目（未发布待定）
- [ ] 市场发布说明定稿（草稿见 CHANGELOG 要点，提审时按市场字数裁剪）

## 1. 构建前验收（两端都过才打 release 包）
### 安卓
```powershell
cd D:\.CodeSpace\projects\FitTracker\apps\android
.\gradlew.bat :app:testDebugUnitTest assembleDebug
adb install -r app\build\outputs\apk\debug\app-debug.apk
```
- [ ] 全量单测通过（851+，含动作库条数/启动页/计划组/预览用例）
- [ ] 真机走查：启动页描绘、底栏、回顾六卡、计划组 F 拖选与点回周一、动作行 Sheet、动作库滚动性能、返回箭头、训练预览与开始训练一致、登录与云同步
### 鸿蒙
- [ ] DevEco 打开 apps\harmony，编译通过（Canvas 环标/箭头、LazyForEach、Sheet 回调、blur/linearGradient 路径首次验证）
- [ ] ohosTest 通过
- [ ] 模拟器/真机走查同安卓清单

## 2. Release 构建与验签
### 安卓（签名配置读 local.properties 的 release.* 四项，缺失时产出未签名包，必须验签）
```powershell
cd D:\.CodeSpace\projects\FitTracker\apps\android
.\gradlew.bat :app:assembleRelease
# 产物 app\build\outputs\apk\release\app-release.apk
apksigner verify --print-certs app\build\outputs\apk\release\app-release.apk
```
- [ ] apksigner 验签通过且证书为 release 证书（不是 debug、不是未签名）
- [ ] 如上 Google Play 再跑 :app:bundleRelease 产 AAB；国内渠道用 APK
- [ ] R8 当前关闭（isMinifyEnabled=false），如要开启单独回归，不临提审改
### 鸿蒙（口径见 docs/release/release-build-runbook.md §14）
```powershell
cd D:\.CodeSpace\projects\FitTracker\apps\harmony
node tools\check-release-readiness.mjs
devecocli build --product default --build-mode release
```
- [ ] check-release-readiness exit 0
- [ ] 产物 build\outputs\default\菲特-default-signed.app（上架包）+ entry\build\default\outputs\default\entry-default-signed.hap（验收包），无 "Will skip sign" 警告
- [ ] .app 内 profile type=release（runbook §14 的 grep 判据）
- [ ] release 包复测：冷启动、登录、云同步 JSON 往返、训练全流程、备份导入导出（混淆开启）

## 3. 市场材料
- [ ] 最终 release 包实拍截图 5–8 张（清单 docs/release/store-listing-screenshot-checklist.md）：首页、计划、训练预览、训练执行、完成摘要、回顾、动作库、我的
- [ ] 图标沿用现图标（用户定不换）
- [ ] 隐私政策/用户协议与强制登录、云同步口径一致（docs/legal/）
- [ ] 提审说明注明：强制登录、账号与云同步为本版变化

## 4. 资质待确认（外部前置，周期不可控，先确认再排日期）
- [ ] APP 备案号（材料 docs/release/beian-materials.md、beian-website.md、gongan-beian-form.md）
- [ ] 软件著作权受理/下证（docs/release/software-copyright*.md；是否提审强制以 AGC 提审页为准）
- [ ] AppGallery Connect 应用条目与提审必填项核对
- [ ] 安卓各渠道开发者账号与资质
- [ ] 微信/QQ/华为登录开放平台资质与真机开通核销（代码已接入、配置门控，未配置显示「暂未开通」）

## 5. 签名与仓库卫生（只核查不改历史）
- [ ] 安卓 release keystore 离线备份确认（丢失无法更新已上架应用）
- [ ] 鸿蒙签名材料在仓库外（runbook §11/§14 口径），打包前按 runbook 恢复、打包后确认仓库内配置处置
- [ ] git 追踪核查（用户在仓库根目录跑，结果发回）：
```powershell
cd D:\.CodeSpace\projects\FitTracker
git status --porcelain
git ls-files | Select-String -Pattern "local\.properties|build-profile\.json5|\.jks$|\.keystore$|\.p12$|release-local"
```
  期望：敏感文件不被追踪；如有命中先停下处理再提审，不在本清单内改历史。

## 6. 提审顺序
1. 双端验收过 → 打 release 包并验签 → release 包复测
2. 实拍截图、定稿发布说明
3. 资质齐备后提审（鸿蒙 AGC + 安卓渠道），提审动作由用户确认后执行
