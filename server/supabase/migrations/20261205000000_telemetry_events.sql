-- FitTracker · 埋点事件表迁移（最小埋点，服务端契约）
--
-- 执行方式（与其他迁移一致）：
--   ① Supabase Dashboard → SQL Editor → 粘贴本文件全文 → Run
--   ② supabase link --project-ref <YOUR_PROJECT_REF> && supabase db push
--   ③ 自托管栈：sg docker -c "docker exec -i supabase-db psql -U postgres -d postgres" < 本文件
--
-- 前置：20261004000000_snapshots.sql（本文件引用 auth.uid() 与 auth.users 体系）。
-- 幂等性：create table/function/policy 全部带 if not exists / or replace / drop policy if exists，
--   空库与现有库各跑一次结果一致，重复执行不报错、不丢数据。
--
-- ── 定位 ─────────────────────────────────────────────────────────────────────
-- 只收 6 个白名单事件的「计数型」埋点：哪个安装（install_id）在什么版本、什么平台、什么时候
-- 触发了哪个事件名。**不是行为日志**：没有任何能关联到具体用户或具体训练内容的字段。
-- 事件清单（删掉 launch，不要加回去）：
--   login_success / home_empty_state_shown / plan_enabled /
--   workout_started / workout_completed / review_viewed
--
-- ── 写入端点（客户端按这个接，改一次客户端就要改一次）────────────────────────
-- 用 PostgREST 直写，不引 Edge Function，也不包 RPC 层：登录态 JWT + 表 RLS 就是全部鉴权边界。
--
--   POST {SUPABASE_URL}/rest/v1/telemetry_events
--   apikey: <publishable key>
--   Authorization: Bearer <登录态 access_token>        -- 匿名不带 → 401
--   Content-Type: application/json
--   Prefer: return=minimal
--   体：单条对象
--     {"event_name":"plan_enabled","occurred_at":"2026-12-05T09:12:33Z",
--      "install_id":"8f3c1d2e9a7b4c60","platform":"harmony","app_version":"1.0.0",
--      "props":{"source":"preset"}}
-- 码：201 已接受（含开关关闭时不落库；非法事件也返回 201，只是进了拒绝表）/ 401 无 token 或匿名 /
--     400 仅 body 不是合法 JSON（结构兜底）。非法事件名、未知键、越界值**不会**返回 4xx。
--   不要发数组：一条非法就会让整批 400，把合法事件一起丢掉。逐条发。
--
-- 非法事件的「客户端可见性」不在这里：客户端发送前用白名单自校验（见下行），
-- 非法事件不上报，本地记数不记内容。服务端只管「行级丢弃 + 记账」。
--
-- ── 白名单只有一份，两端从它派生 ───────────────────────────────────────────
-- 真源是本文件里的 telemetry_known_events() / telemetry_event_props_allowlist() /
-- telemetry_event_prop_values() 三个函数。导出物：contracts/telemetry-events.json
-- （node tools/export-telemetry-catalog.mjs 生成，可直接给客户端做发送前自校验；
--   生成物与 SQL 不一致、或双端目录与它不一致，CI 直接红）。
--
-- ── 非法载荷 = 行级丢弃 + 记账（不 raise，也不静默丢）─────────────────────
-- 事件名不在清单、props 键不在白名单、值越界、类型不对、大小写变形（如 Plan_Enabled）：
-- 守卫 RETURN NULL 丢掉该行 → 同一条语句照常提交 → 拒绝计数**真的写进** telemetry_rejections。
-- 为什么不用 RAISE：直写时一条非法会让客户端拿 400（客户端无法区分“该重试”与“别重试”），
-- 而批量数组时一条非法会让整批回滚，把合法事件一起丢掉；且 RAISE 时同事务计数会一起回滚，账本只能是假的。
-- reason 取值：
--   event_name_not_allowed / platform_not_allowed / install_id_invalid /
--   app_version_invalid / occurred_at_out_of_range / props_not_object /
--   privacy_forbidden_key / props_key_not_allowed / props_value_not_allowed
--
-- ── 拒绝表只存 reason 与条数，不存任何客户端值 ───────────────────────────────
-- 一个写错的客户端可能把手机号发进 `method` 或 `event_name`；把原始值写进拒绝表就等于
-- 「在隐私校验分支里把隐私数据收了下来」。所以 telemetry_rejections 的列只有
-- (id, reason, event_count, reported_at)，**没有 jsonb 载荷列**。
-- （tools/check-telemetry-sql.test.mjs 用静态断言盯着这条）
--
-- ── 隐私红线（改动本文件前先读这一节，review checklist 逐条对照）───────────────
-- props 白名单之外的一切键一律丢弃并记账。以下载荷**永久禁止**：
--   userId / user_id / uid、phone、email、nickname、height、weight、bodyFat、
--   measurements、planId、plan_id、sessionId、session_id、weight_kg、reps、sets、
--   duration、任何系统设备标识（OAID/AAID/UDID/deviceId）、任何自由文本（notes/query/…）。
--   planId / sessionId 同样禁止——它们能把事件与「某个用户的某次训练内容」关联起来。
-- install_id 是每次安装随机生成的一次性标识，不是 OAID/AAID/UDID/deviceId；
--   **它从不与任何用户标识一起发送、存储或关联**：本表没有 user_id 列，守卫不写
--   auth.uid()，库内没有 install_id → user 的映射表/视图/外键。将来若要关联，先报备。
--   服务端只校验形状（^[A-Za-z0-9_-]{8,64}$），不归一化、不去重、不派生；
--   「同一安装不变」由客户端持久化保证——**能校验「这是同一台设备」，就等于做了设备指纹**，
--   那正好是隐私红线要避开的东西，所以服务端故意不做这个校验。
--
-- ── 写入权限（客户端只能写、不能读）────────────────────────────────────────
-- RLS 开启，只建一条 insert 策略（to authenticated），不建 select / update / delete 策略：
--   · 匿名（anon，无 token）写入 → 无 insert 授权、无策略匹配 → 401 / permission denied；
--   · 登录态 → 只能 insert；select 因无策略被拒（零行或 permission denied，取决于 grant）；
--   · 读全量事件只走 service_role（服务端密钥 / Dashboard / 后台），客户端永远拿不到。
-- 不开放匿名写入：曾经用于上报 launch 的匿名口子已从事件清单删除，不要为兼容重新打开。
--
-- ── 开关默认关闭（产品选的口径，不是可选配置）──────────────────────────
-- 用户 2026-12-05 已签认条款，并自己选了**默认关闭**——签认 ≠ 立即开采集。
-- 因此 telemetry_config.enabled 默认 false；关闭时守卫直接 RETURN NULL：不计拒绝、不落库（仍 201）。
-- 代码可发、表可建、数据不采。开启前需同时满足：政策文本四处落地 / 迁移已上线且自检过 /
-- 用户明确说「开」。这三条也写在 server/deploy/README.md「开关操作」节里。
--
-- ── 保留期 180 天（当前为手动清理，无 pg_cron 依赖）─────────────────────
-- select public.telemetry_purge();   -- 同时清理事件表与拒绝表里 180 天前的数据
-- ⚠ 首次应清日期 **2027-06-05**（首个事件入库日 + 180 天，随实际上线日顺推）。
--   手动清理在无人值守的项目里等于不清理：这个日期同时挂在 .rivet/COMMAND.md
--   的「待办（挂到期日）」里，到那天只需跑一行。
-- 运维口径见 server/deploy/README.md「埋点表运维」一节。

-- ── 1. 单行开关（默认关闭） ─────────────────────────────────────────────────
create table if not exists public.telemetry_config (
  singleton  boolean primary key default true,
  enabled    boolean not null default false,
  updated_at timestamptz not null default now(),
  constraint telemetry_config_single_row check (singleton)
);

insert into public.telemetry_config (singleton, enabled)
values (true, false)
on conflict (singleton) do nothing;

alter table public.telemetry_config enable row level security;
-- 不建任何策略：客户端（anon / authenticated）读不到开关、也改不了开关。
-- 只有表 owner / service_role 能读写。

-- ── 2. 事件表 ───────────────────────────────────────────────────────────────
create table if not exists public.telemetry_events (
  id           uuid primary key default gen_random_uuid(),
  event_name   text not null,
  occurred_at  timestamptz not null,
  received_at  timestamptz not null default now(),
  install_id   text not null,
  platform     text not null,
  app_version  text not null,
  props        jsonb,
  -- 兜底约束：守卫先做白名单与值域判定，这里是绕过触发器的写入路径（表 owner 直灌）的最后一道。
  constraint telemetry_events_install_id_shape check (install_id ~ '^[A-Za-z0-9_-]{8,64}$'),
  constraint telemetry_events_platform_allowed check (platform in ('harmony', 'android')),
  constraint telemetry_events_app_version_shape check (app_version ~ '^[A-Za-z0-9._+-]{1,32}$'),
  constraint telemetry_events_props_is_object check (props is null or jsonb_typeof(props) = 'object')
);

create index if not exists idx_telemetry_events_name_occurred
  on public.telemetry_events (event_name, occurred_at desc);
create index if not exists idx_telemetry_events_install
  on public.telemetry_events (install_id);

-- ── 3. 拒绝表（一行一条被丢弃的事件；只记 reason，没有任何载荷列） ─────────
-- 行为口径 v3：非法载荷**整行丢弃**（触发 RETURN NULL）并把这一条记到这里，
-- 客户端拿到的仍是 201（不把错误推回用户路径）。行级丢弃时 INSERT 语句会正常提交，
-- 所以这里的行是真的（不会随事务回滚）——这也是不用 RAISE 的原因。
-- 一行一条：`select reason, count(*)` 就是拒绝分布，不需要额外聚合列。
create table if not exists public.telemetry_rejections (
  id          bigserial primary key,
  reason      text not null,
  received_at timestamptz not null default now()
);

create index if not exists idx_telemetry_rejections_reason
  on public.telemetry_rejections (reason, received_at desc);

alter table public.telemetry_rejections enable row level security;
-- 不建任何策略：拒绝计数是运维面数据，只给 service_role / 后台看。

-- ── 4. 白名单（单一事实源；tools/check-telemetry-sql.test.mjs 盯着它与双端目录一致）─
-- 事件名：唯一清单。allowlist 函数里出现但这里没有的事件名 = 写不进去（先过事件名闸门）。
create or replace function public.telemetry_known_events()
returns text[]
language sql
immutable
set search_path = pg_catalog, pg_temp
as $$
  select array[
    'login_success',
    'home_empty_state_shown',
    'plan_enabled',
    'workout_started',
    'workout_completed',
    'review_viewed'
  ];
$$;

-- 每个事件允许的 props 键（空数组 = 不带 props）。
create or replace function public.telemetry_event_props_allowlist(p_event_name text)
returns text[]
language sql
immutable
set search_path = pg_catalog, pg_temp
as $$
  select a.keys
  from (values
    ('login_success',           array['method']),
    ('home_empty_state_shown',  array[]::text[]),
    ('plan_enabled',            array['source']),
    ('workout_started',         array['entry']),
    ('workout_completed',       array['exercise_count']),
    ('review_viewed',           array[]::text[])
  ) as a(event_name, keys)
  where a.event_name = p_event_name;
$$;

-- 枚举型 props 的合法值；整数型（exercise_count）不在此表，由下面的 bounds 表定区间。
create or replace function public.telemetry_event_prop_values(p_event_name text, p_key text)
returns text[]
language sql
immutable
set search_path = pg_catalog, pg_temp
as $$
  select v.values
  from (values
    ('login_success',    'method', array['phone', 'email', 'wechat', 'qq', 'huawei']),
    ('plan_enabled',     'source', array['preset', 'goal', 'first_workout']),
    ('workout_started',  'entry',  array['home', 'plan', 'continue', 'first_workout'])
  ) as v(event_name, key, values)
  where v.event_name = p_event_name and v.key = p_key;
$$;

-- 整数型 props 的闭区间 [min, max]。
-- exercise_count 下界是 1：0 等于「完成了一场 0 个动作的训练」，与 NULL 一样无意义，属于非法。
create or replace function public.telemetry_event_prop_bounds(p_event_name text, p_key text)
returns integer[]
language sql
immutable
set search_path = pg_catalog, pg_temp
as $$
  select v.bounds
  from (values
    ('workout_completed', 'exercise_count', array[1, 500])
  ) as v(event_name, key, bounds)
  where v.event_name = p_event_name and v.key = p_key;
$$;

-- 隐私红名单：命中即丢弃并记账（比「未知键」更早判，给出更准确的 reason）。
create or replace function public.telemetry_forbidden_props()
returns text[]
language sql
immutable
set search_path = pg_catalog, pg_temp
as $$
  select array[
    'userid', 'user_id', 'uid', 'account', 'account_id',
    'phone', 'mobile', 'email',
    'nickname', 'name', 'avatar',
    'height', 'weight', 'bodyfat', 'body_fat', 'measurements',
    'planid', 'plan_id', 'sessionid', 'session_id', 'dayid', 'day_id',
    'weight_kg', 'reps', 'sets', 'duration', 'duration_seconds', 'volume',
    'oaid', 'aaid', 'udid', 'deviceid', 'device_id', 'imei', 'mac', 'ip',
    'note', 'notes', 'text', 'query', 'keyword', 'message'
  ];
$$;

-- ── 5. 行级丢弃的唯一出口 ───────────────────────────────────────────────────
-- 只做一件事：把这一次丢弃记一行（reason），由调用方随后 RETURN NULL 把该行丢掉。
-- **不存任何客户端值**：没有 detail、没有原文字段（写错的客户端把手机号发进 method 时，
-- 这里只会多一行 props_value_not_allowed，手机号本身进不了库）。
create or replace function public.telemetry_record_rejection(p_reason text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.telemetry_rejections (reason) values (p_reason);
end;
$$;

-- ── 6. 入口守卫：开关 → 事件名 → 基础形状 → props ───────────────────────────
create or replace function public.telemetry_guard_ingest()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_enabled   boolean;
  v_allowed   text[];
  v_keys      text[];
  v_unknown   text[];
  v_forbidden text[];
  v_key       text;
  v_value     jsonb;
  v_enum      text[];
  v_bounds    integer[];
  v_raw       text;
begin
  -- 主键与接收时间由服务端定，客户端传什么都覆盖（避免 id 冲撞与时间伪造）。
  new.id := gen_random_uuid();
  new.received_at := now();

  -- ① 总开关：关闭时直接丢行，**不记拒绝**（那是产品开关，不是非法载荷）。
  select enabled into v_enabled from public.telemetry_config where singleton;
  if v_enabled is not true then
    return null;
  end if;

  -- ② 事件名白名单（严格区分大小写，不做归一化；也挡住了 launch）
  v_allowed := public.telemetry_event_props_allowlist(new.event_name);
  if v_allowed is null then
    perform public.telemetry_record_rejection('event_name_not_allowed');
    return null;
  end if;

  -- ③ 基础字段形状
  if new.platform is null or new.platform not in ('harmony', 'android') then
    perform public.telemetry_record_rejection('platform_not_allowed');
    return null;
  end if;

  if new.install_id is null or new.install_id !~ '^[A-Za-z0-9_-]{8,64}$' then
    perform public.telemetry_record_rejection('install_id_invalid');
    return null;
  end if;

  if new.app_version is null or new.app_version !~ '^[A-Za-z0-9._+-]{1,32}$' then
    perform public.telemetry_record_rejection('app_version_invalid');
    return null;
  end if;

  -- 客户端时间：允许离线补报 30 天，向前最多容忍 1 天时钟漂移。
  if new.occurred_at is null
     or new.occurred_at < now() - interval '30 days'
     or new.occurred_at > now() + interval '1 day' then
    perform public.telemetry_record_rejection('occurred_at_out_of_range');
    return null;
  end if;

  -- ④ props 必须是对象
  if new.props is not null and jsonb_typeof(new.props) <> 'object' then
    perform public.telemetry_record_rejection('props_not_object');
    return null;
  end if;

  if new.props is not null and new.props <> '{}'::jsonb then
    select array_agg(k) into v_keys from jsonb_object_keys(new.props) as k;

    -- 隐私红名单先判（reason 更准）；归一成小写再比，`userId` 也算命中。
    select array_agg(k) into v_forbidden
    from unnest(v_keys) as k
    where lower(k) = any (public.telemetry_forbidden_props());

    if coalesce(array_length(v_forbidden, 1), 0) > 0 then
      perform public.telemetry_record_rejection('privacy_forbidden_key');
      return null;
    end if;

    -- 未知键：不在本事件白名单里
    select array_agg(k) into v_unknown
    from unnest(v_keys) as k
    where not (k = any (v_allowed));

    if coalesce(array_length(v_unknown, 1), 0) > 0 then
      perform public.telemetry_record_rejection('props_key_not_allowed');
      return null;
    end if;
  end if;

  -- ⑤ 值域：枚举型按键比对，整数型按 [min, max] 闭区间（exercise_count 下界 1，0 非法）
  for v_key, v_value in select e.key, e.value from jsonb_each(coalesce(new.props, '{}'::jsonb)) as e(key, value) loop
    v_enum := public.telemetry_event_prop_values(new.event_name, v_key);
    if v_enum is not null then
      if jsonb_typeof(v_value) <> 'string'
         or not ((v_value #>> '{}') = any (v_enum)) then
        perform public.telemetry_record_rejection('props_value_not_allowed');
        return null;
      end if;
    else
      v_bounds := public.telemetry_event_prop_bounds(new.event_name, v_key);
      if v_bounds is null then
        -- 白名单里有这个键，却没有枚举也没有区间 = 白名单配置错误，宁可拒掉也不能收下
        perform public.telemetry_record_rejection('props_value_not_allowed');
        return null;
      end if;
      v_raw := v_value #>> '{}';
      if jsonb_typeof(v_value) <> 'number'
         or v_raw !~ '^[0-9]{1,3}$'
         or v_raw::numeric < v_bounds[1]
         or v_raw::numeric > v_bounds[2] then
        perform public.telemetry_record_rejection('props_value_not_allowed');
        return null;
      end if;
    end if;
  end loop;

  return new;
end;
$$;

drop trigger if exists trg_telemetry_guard_ingest on public.telemetry_events;
create trigger trg_telemetry_guard_ingest
  before insert on public.telemetry_events
  for each row
  execute function public.telemetry_guard_ingest();

-- ── 7. 保留期清理（180 天；当前手动，见文件头） ─────────────────────────────
create or replace function public.telemetry_purge(p_keep_days integer default 180)
returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_keep    integer := greatest(coalesce(p_keep_days, 180), 1);
  v_deleted bigint := 0;
begin
  delete from public.telemetry_events
  where received_at < now() - make_interval(days => v_keep);
  get diagnostics v_deleted = row_count;

  delete from public.telemetry_rejections
  where received_at < now() - make_interval(days => v_keep);

  return v_deleted;
end;
$$;

-- ── 8. 权限收口 ─────────────────────────────────────────────────────────────
alter table public.telemetry_events enable row level security;

-- 先收回 PUBLIC 的默认权限（Postgres 对新建表默认给 PUBLIC 部分权限，Supabase 另有默认 grant）
revoke all on public.telemetry_events from public;
revoke all on public.telemetry_config from public;
revoke all on public.telemetry_rejections from public;
revoke all on sequence public.telemetry_rejections_id_seq from public;

-- 唯一的写入策略：登录态、只能 insert。
drop policy if exists "telemetry_events_insert_authenticated" on public.telemetry_events;
create policy "telemetry_events_insert_authenticated"
  on public.telemetry_events
  for insert
  to authenticated
  with check (auth.uid() is not null);

-- 不建 select / update / delete 策略 —— 缺策略即拒绝。

-- 角色级授权：Supabase 上 anon / authenticated / service_role 都存在；裸 Postgres（自测）时跳过。
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on public.telemetry_events from anon';
    execute 'revoke all on public.telemetry_config from anon';
    execute 'revoke all on public.telemetry_rejections from anon';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'grant insert on public.telemetry_events to authenticated';
    execute 'revoke select, update, delete, truncate, references, trigger on public.telemetry_events from authenticated';
    execute 'revoke all on public.telemetry_config from authenticated';
    execute 'revoke all on public.telemetry_rejections from authenticated';
    execute 'revoke all on function public.telemetry_known_events() from authenticated';
    execute 'revoke all on function public.telemetry_event_props_allowlist(text) from authenticated';
    execute 'revoke all on function public.telemetry_event_prop_values(text, text) from authenticated';
    execute 'revoke all on function public.telemetry_event_prop_bounds(text, text) from authenticated';
    execute 'revoke all on function public.telemetry_forbidden_props() from authenticated';
    execute 'revoke all on function public.telemetry_record_rejection(text) from authenticated';
    execute 'revoke all on function public.telemetry_purge(integer) from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant select, insert, update, delete on public.telemetry_events to service_role';
    execute 'grant select, update on public.telemetry_config to service_role';
    execute 'grant select on public.telemetry_rejections to service_role';
    execute 'grant usage, select on sequence public.telemetry_rejections_id_seq to service_role';
    execute 'grant execute on function public.telemetry_purge(integer) to service_role';
  end if;
end;
$$;

-- 默认 PUBLIC 的执行权也收回（create function 默认 grant execute to public）
revoke all on function public.telemetry_known_events() from public;
revoke all on function public.telemetry_event_props_allowlist(text) from public;
revoke all on function public.telemetry_event_prop_values(text, text) from public;
revoke all on function public.telemetry_event_prop_bounds(text, text) from public;
revoke all on function public.telemetry_forbidden_props() from public;
revoke all on function public.telemetry_record_rejection(text) from public;
revoke all on function public.telemetry_purge(integer) from public;

-- ── 9. 自检（执行后可在 SQL Editor 直接跑，确认口径） ─────────────────────────
--   select enabled from public.telemetry_config;                                                  -- 必须是 false
--   select polname, polcmd from pg_policy where polrelid = 'public.telemetry_events'::regclass;   -- 只应有 insert（polcmd = a）
--   select public.telemetry_known_events();                                                       -- 6 个事件名，无 launch
--   select reason, sum(event_count) from public.telemetry_rejections                              -- 拒绝分布（24h）
--     where received_at > now() - interval '24 hours' group by 1 order by 2 desc;
--   -- 行级丢弃自测（开关开着时跑，不会报错、不落行，但拒绝表 +1）
--   -- insert into public.telemetry_events (event_name, occurred_at, install_id, platform, app_version, props)
--   --   values ('launch', now(), 'probe-install-0001', 'harmony', '1.0.0', null);
--   --   values ('workout_completed', now(), 'probe-install-0001', 'harmony', '1.0.0', '{"exercise_count":0}');  -- 0 也算非法
