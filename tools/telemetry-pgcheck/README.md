# 埋点迁移的真 Postgres 验证（dev-only）

> **层级**：L3 参考（工具说明，不是规范）
> **单独跑**：`cd tools/telemetry-pgcheck && npm i && node run.mjs`

## 这是什么

`server/supabase/migrations/20261205000000_telemetry_events.sql` 的**行为**验证。
CI 没有 postgres，`tools/check-telemetry-sql.test.mjs` 只能做静态断言（守卫里写了 `RAISE`、
拒绝表不存在、列集对不对）；「非法载荷到底会不会落库」「另一账号到底能不能 SELECT」
只有真跑库才作数。本目录就是那个「真跑库」的入口。

用 [PGlite](https://github.com/electric-sql/pglite)（Postgres 编译成 WASM）在内存里起一台
真 Postgres，按 Supabase 的基线（`baseline.sql`：`auth.uid()` + `anon` / `authenticated` /
`service_role` 角色 + `storage` 桩）把迁移跑两遍，再逐条断言行为。

## 依赖（dev-only，不进生产构建）

- 唯一依赖：`@electric-sql/pglite`（版本钉在 `package.json`）
- `private: true` 的子包，仓库根**没有** package.json 依赖它，CI 也不跑它
- `**/node_modules` 已在 `.gitignore` 里；`npm i` 只在本目录产生 `node_modules`，
  不参与鸿蒙/安卓/web 的任何构建

## 怎么跑

```bash
cd tools/telemetry-pgcheck
npm i            # 只首次；装 dev 依赖
node run.mjs     # 或 npm run check
```

不需要 postgres、不需要 docker、不联网（装完依赖后）、不写盘（内存库）。

## 输出格式

每条一行 `PASS` / `FAIL` + 末尾一行可解析汇总：

```
[pgcheck] ok=N fail=0
```

`N` 是本次跑过的断言条数（会随用例增减而变，不要在任何文档里写死具体数字）。
解析只认 `ok=` / `fail=` 两个值；**引用结果时请带命令**：

```
$ cd tools/telemetry-pgcheck && node run.mjs
[pgcheck] ok=N fail=0      # N 以实际输出为准
```

有 `FAIL` 时退出码为 1，并在汇总后列出失败项。脚本中断（例如依赖没装）时也会打印
`[pgcheck] ok=… fail=…` 一行，便于机器解析。

## 跑之前要满足的前提

- 迁移文件在 `server/supabase/migrations/20261205000000_telemetry_events.sql`
  （脚本按仓库相对路径解析，与 cwd 无关）
- 前 4 个迁移存在（`snapshots` / `content_library` / `snapshot_mirror` / `exercise_media`）：
  「现有库」那一轮会把它们一起跑。缺了会直接报错停下——**不静默跳过**。

## 它验证了什么

- 空库（只有基线）与现有库（4 个既有迁移 + 本迁移）各跑一次；本迁移再跑一次（幂等）；
- 开关默认 `false`；关闭时**连非法载荷也不报错**、不落库；
- 匿名写被拒（线上对应 401）；登录态可写；另一账号 SELECT / UPDATE / DELETE 全被拒；
- 12 例非法载荷逐条拿到 `telemetry_reject:<reason>`，且都不进事件表；
- `exercise_count` 区间 `[1, 500]`：`0 / -1 / 2.5 / "3" / 501` 拒，`1 / 500` 收；
- 拒绝话术（detail）不回显客户端值（拿手机号塞 `method` 做反例）；
- 不存在 `telemetry_rejections` 表、不存在 `telemetry_ingest` RPC；
- `telemetry_purge()` 清掉 180 天前的行；
- 空库与现有库的事件表列集一致。

## 它验证不了什么（别把绿读成「上线没问题」）

- **不是 PostgREST 端到端**：`P0001 → HTTP 400` 的映射要上线后 curl 一次才算验证，
  命令在 `server/deploy/README.md`「上线后必做的一条补测」。
- **版本差异**：PGlite 的 PG 版本与服务器的 PG15 不完全一致；SQL 只用稳定语法，但服务器上
  没跑过。
- **不验证客户端**：发送前自校验、本地按 reason 计数、`4xx 不重试 / 不上抛 UI` 都是移动端的活。
- **不验证 RLS 之外的权限面**：如 storage / auth schema 的真实策略（本脚本只搭桩）。

## 和 CI 的分工

| 入口 | 环境 | 管什么 |
|---|---|---|
| `tools/check-telemetry-sql.test.mjs` | CI（`node tools/run-tests.mjs`） | 静态契约：白名单与双端目录一致、只 insert 策略、硬拒形态、列集、开关默认关、幂等写法 |
| `apps/harmony/tools/check-parity.mjs` | CI（鸿蒙门禁第 6 项） | 服务端白名单 ↔ 鸿蒙目录 ↔ 安卓目录三方一致 |
| `tools/export-telemetry-catalog.mjs --check` | CI（同上测试内） | `contracts/telemetry-events.json` 与 SQL 白名单一致 |
| **本目录** | 手工 / 本机 | 行为：RLS、硬拒、区间、开关、保留期 |

CI 不跑本目录，是因为它需要 npm 依赖；把静态断言与行为验证分开，CI 才不需要 postgres。
