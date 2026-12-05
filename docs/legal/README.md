# 菲特（FitTracker） 合规材料（legal）

本目录收纳上架所需的用户合规文档。所有内容均依据当前仓库的真实实现撰写（登录为强制前置；数据保存在设备本机，登录后自动同步至自托管 Supabase，服务器 `106.55.37.80`），不声明任何未实现的数据行为。

- `docs/legal/privacy-policy.md` —— 隐私政策
- `docs/legal/user-agreement.md` —— 用户协议

## 事实依据（撰写时已核对）

| 合规结论 | 依据 |
| --- | --- |
| 最小权限 | `entry/src/main/module.json5` 仅声明 `ohos.permission.INTERNET`（用途：账号登录与云同步） |
| 联网范围受限 | 联网行为指向自建身份与数据服务（自托管 Supabase 认证 + 数据存储）；登录时调用微信 / QQ / 华为账号官方 SDK；不集成广告、第三方统计、第三方分享或支付 SDK |
| 本地存储 | 数据经 Preferences 写入应用私有沙箱 |
| 媒体本地化 | 动作素材内置于 `entry/src/main/resources/rawfile/`，不联网加载 |
| 备份能力 | `entry/src/main/resources/base/profile/backup_config.json` 声明 `allowToBackupRestore`，由 `entry/src/main/ets/entrybackupability/EntryBackupAbility.ets` 承接系统备份回调 |

## 应用内展示

登录 / 注册页的协议勾选行与设置页「隐私说明」均经 `features/settings/pages/LegalDocPage`（路由常量 `AppRoutes.LEGAL_DOC`）打开，渲染的是 `entry/src/main/resources/rawfile/legal/privacy-policy.txt` 与 `entry/src/main/resources/rawfile/legal/user-agreement.txt`——本目录两份 md 的逐字转换副本（去除 `#`/`**`/`` ` `` 标记与表格分隔行，正文逐字保留）。修改正文或替换占位符后，必须用 `node tools/convert-legal-docs.mjs` 重生成 rawfile 副本，两者不得漂移。

## 上线前必须补齐（状态 · 2026-10-03）

- [x] **开发者主体名称**：`EarthRhythm` 已替换（两份 md + 应用内 rawfile 副本已重生成）；
- [x] **联系邮箱**：`1930808767@qq.com` 已替换（同上）；
- [x] **「最后更新」日期**：已更新为 2026-10-28；
- [ ] 若上线主体为个人，请核对应用市场对个人开发者的资质要求（待确认主体性质：个人 / 企业）。
- [ ] **真短信启用（上架后）**：手机验证码短信通道走自托管 Supabase 的 `server/deploy/sms-hook`（见 `server/deploy/.env.template` 的 B 段）；启用时复核本目录隐私政策论述。
- [ ] **英文稿母语/法务复审（上架前必须）**：`apps/android/app/src/main/assets/legal/privacy-policy.en.txt` 为中文稿的对应翻译（2026-12-05 新增第七节「Usage statistics」），**尚未经母语或法务复审**。上架前必须复审；复审前英文界面用户的政策承诺以翻译稿为准，存在措辞风险。
- [ ] **解释文案要两个触点，文案必须同一句**（2026-12-05 定）：
      统一文案：**默认关闭；开启后才会收集事件名与版本，不含任何内容。**
      1. **应用内一次性通知（上架前必须）**：政策开头自拘束条款写着 “this policy will be updated accordingly and you will be notified in the app”。新版本首次启动一次性提示，可关闭，只说“新增可选的匿名使用数据统计，默认关闭”。
      **告知条的失败方向（2026-12-05 定，不得当 bug 修掉）**：持久化读取失败时，**必须按“未读过”处理并再次展示**——这是法定告知，不是普通提示。漏告知不可撤回，多告知可撤回，两类失败代价不对称。不要为了“减少骚扰”改成“读失败按已看过处理”。另：进程内只展示一次；连续读失败时不要弹多个，但要在日志留一条可查记录。
      2. **设置页「数据与隐私」节 meta（就地解释）**：安卓 `FtSettingsSection.metaRes` 已有机制（当前仅「关于」使用）；鸿蒙节模型需同步加 `metaRes` 机制。
      **为什么不能只做 meta**：meta 离开关远，用户拨开关时不会抬头看；只做 meta = 解释了但没在决策点解释。
      **标签保持「匿名使用数据」不动**（`SettingsServiceTest.设置屏文案资源中文逐字对齐原型` 以原型稿为文案真源，不得为变绿而放宽）。
      **行副标题记为后续优化、不列上架阻塞**：两端行组件均无 subtitle 字段（安卓 `FtSettingRow(labelRes/trailing/action/key)`、鸿蒙 `SwitchRow(key/label/on)`），改它需同步动原型与两端布局。
      **上架前时间不够时的砍单顺序（2026-12-05 定）**：先砍节 meta（就地解释，属体验优化），**不可砍通知**——它是政策自拘束条款写下的承诺（“you will be notified in the app”），也是用户唯一会主动看到的一段。

## 已知缺陷（非本次法务提交引入）

- [ ] **鸿蒙三套唯中文字串键不齐**：`settings_row_profile` 在 `zh_CN` / `en_US` 缺失（`base` 38 个键 / `zh_CN` 37 / `en_US` 37）。HEAD 上即不一致，后果是鸿蒙切到非中文语言时设置页少一行文案。复跑方式见下方「复跑自检」。
- [ ] **安卓法务副本无生成器**：`apps/android/app/src/main/assets/legal/` 两份中英文副本**不由** `convert-legal-docs.mjs` 生成（该脚本只处理鸿蒙 rawfile），因此安卓副本必然与 `docs/legal/*.md` 漂移。2026-12-05 已发生一次（`user-agreement` 少一句云同步、多一个“默认”）。建议把脚本扩展到安卓两份，否则只能人工比对。

## 复跑自检

三套本地化字符串资源（`base` / `zh_CN` / `en_US`）的键集必须一致，可用一条命令复跑：

```bash
node -e "const fs=require('fs');const f=['base','zh_CN','en_US'].map(x=>'entry/src/main/resources/'+x+'/element/string.json');const n=f.map(p=>JSON.parse(fs.readFileSync(p,'utf8')).string.map(s=>s.name).sort().join(','));console.log(n[0]===n[1]&&n[0]===n[2]?'locale string keys aligned':'locale string keys MISMATCH')"
```

期望输出 `locale string keys aligned`。

## 维护约定

- 只要版本引入任何**数据采集、联网请求、权限申请**，必须同步修改隐私政策与用户协议，并在应用内提示；
- 若版本新增的能力与本文档所述不符，以代码事实为准，**同时**修正文档与代码，不允许文档先于实现"美化"。
