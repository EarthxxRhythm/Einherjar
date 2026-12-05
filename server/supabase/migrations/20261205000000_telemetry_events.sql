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
-- ── 隐私红线（改动本文件前先读这一节，review checklist 逐条对照）───────────────
-- props 白名单之外的一切键一律丢弃并计入 telemetry_rejections。以下载荷**永久禁止**：
--   userId / user_id / uid、phone、email、nickname、height、weight、bodyFat、
--   measurements、planId、plan_id、sessionId、session_id、weight_kg、reps、sets、
--   duration、任何系统设备标识（OAID/AAID/UDID/deviceId）、任何自由文本（notes/query/…）。
--   planId / sessionId 同样禁止——它们能把事件与「某个用户的某次训练内容」关联起来。
-- install_id 是每次安装随机生成的一次性标识，不是 OAID/AAID/UDID/deviceId；
--   它随重装更换（客户端负责），服务端只原样存储，不解析、不关联账号。
--
-- ── 写入权限（客户端只能写、不能读）────────────────────────────────────────
-- RLS 开启，只建一条 insert 策略（to authenticated），不建 select / update / delete 策略：
--   · 匿名（anon，无 token）写入 → 无 insert 授权、无策略匹配 → 401 / permission denied；
--   · 登录态 → 只能 insert；select 因无策略被拒（零行或 permission denied，取决于 grant）；
--   · 读全量事件只走 service_role（服务端密钥 / Dashboard / 后台），客户端永远拿不到。
-- 不开放匿名写入：曾经用于上报 launch 的匿名口子已从事件清单删除，不要为兼容重新打开。
--
-- ── 开关默认关闭（硬门禁，不是可选配置）──────────────────────────────────
-- docs/legal/privacy-policy.md 目前明文承诺「不采集埋点与使用行为统计」；
-- 条款草稿在写、用户未签认。因此 telemetry_config.enabled 默认 false，
-- 关闭时 BEFORE INSERT 触发器直接 RETURN NULL：客户端写入既不落库、也不报错。
-- 代码可发、数据不采。放开开关前必须先拿到用户对隐私政策改动的签认。
--
-- ── 保留期 180 天（当前为手动清理，无 pg_cron 依赖）─────────────────────
-- 本迁移不注册定时任务（自托管栈未确认 pg_cron 可用），首版为手动：
--   select public.telemetry_purge();            -- 清理 180 天前的数据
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
  -- 兜底约束：触发器先做「丢弃 + 计数」，这里是绕过触发器的写入路径（表 owner 直灌）的最后一道。
  constraint telemetry_events_install_id_shape check (install_id ~ '^[A-Za-z0-9_-]{8,64}$'),
  constraint telemetry_events_platform_allowed check (platform in ('harmony', 'android')),
  constraint telemetry_events_app_version_shape check (app_version ~ '^[A-Za-z0-9._+-]{1,32}$'),
  constraint telemetry_events_props_is_object check (props is null or jsonb_typeof(props) = 'object')
);

create index if not exists idx_telemetry_events_name_occurred
  on public.telemetry_events (event_name, occurred_at desc);
create index if not exists idx_telemetry_events_install
  on public.telemetry_events (install_id);

-- ── 3. 拒绝计数表（被丢弃的脏载荷落这里，不落事件表） ────────────────────────
-- 为什么不用 RAISE EXCEPTION：触发器里 raise 会把同一事务内的计数一起回滚，
-- 「拒绝」就变成不可观测。这里 BEFORE INSERT 拦截 + RETURN NULL，脏载荷整行进拒绝表，
-- 事件表只留合法行；拒绝量用 select reason, count(*) 即可看。
create table if not exists public.telemetry_rejections (
  id          bigserial primary key,
  event_name  text,
  reason      text not null,
  detail      jsonb,
  received_at timestamptz not null default now()
);

create index if not exists idx_telemetry_rejections_reason
  on public.telemetry_rejections (reason, received_at desc);

alter table public.telemetry_rejections enable row level security;
-- 同样不建策略：拒绝详情可能含客户端原样字段，只给 service_role / 后台看。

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

-- 每个事件允许的 props 键（空数组 = 不带 props）。未知键 → 丢弃 + 计数。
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

-- 枚举型 props 的合法值；整数型（exercise_count）不在此表，由触发器单独判形状。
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

-- 隐私红名单：命中即整行丢弃 + 计数（比「未知键」更早判，给出更准确的 reason）。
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

-- ── 5. 拒绝记账 ─────────────────────────────────────────────────────────────
create or replace function public.telemetry_record_rejection(
  p_event_name text,
  p_reason     text,
  p_detail     jsonb default null
)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  insert into public.telemetry_rejections (event_name, reason, detail)
  values (left(p_event_name, 64), p_reason, p_detail);
$$;

-- ── 6. 入口守卫：开关 → 事件名 → 基础形状 → props ─────────────────────────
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
  v_raw       text;
begin
  -- 主键与接收时间由服务端定，客户端传什么都覆盖（避免 id 冲撞与时间伪造）。
  new.id := gen_random_uuid();
  new.received_at := now();

  -- ① 总开关：关闭时静默丢弃（不报错、不计拒绝——开关关着时全部流量都该落空）。
  select enabled into v_enabled from public.telemetry_config where singleton;
  if v_enabled is not true then
    return null;
  end if;

  -- ② 事件名白名单（也挡住了 launch）
  v_allowed := public.telemetry_event_props_allowlist(new.event_name);
  if v_allowed is null then
    perform public.telemetry_record_rejection(
      new.event_name, 'event_name_not_allowed',
      jsonb_build_object('install_id', new.install_id, 'platform', new.platform));
    return null;
  end if;

  -- ③ 基础字段形状
  if new.platform is null or new.platform not in ('harmony', 'android') then
    perform public.telemetry_record_rejection(
      new.event_name, 'platform_not_allowed', jsonb_build_object('platform', new.platform));
    return null;
  end if;

  if new.install_id is null or new.install_id !~ '^[A-Za-z0-9_-]{8,64}$' then
    perform public.telemetry_record_rejection(
      new.event_name, 'install_id_invalid', jsonb_build_object('install_id', new.install_id));
    return null;
  end if;

  if new.app_version is null or new.app_version !~ '^[A-Za-z0-9._+-]{1,32}$' then
    perform public.telemetry_record_rejection(
      new.event_name, 'app_version_invalid', jsonb_build_object('app_version', new.app_version));
    return null;
  end if;

  -- 客户端时间：允许离线补报 30 天，向前最多容忍 1 天时钟漂移。
  if new.occurred_at is null
     or new.occurred_at < now() - interval '30 days'
     or new.occurred_at > now() + interval '1 day' then
    perform public.telemetry_record_rejection(
      new.event_name, 'occurred_at_out_of_range', jsonb_build_object('occurred_at', new.occurred_at));
    return null;
  end if;

  -- ④ props 必须是对象
  if new.props is not null and jsonb_typeof(new.props) <> 'object' then
    perform public.telemetry_record_rejection(
      new.event_name, 'props_not_object', jsonb_build_object('props_type', jsonb_typeof(new.props)));
    return null;
  end if;

  if new.props is not null and new.props <> '{}'::jsonb then
    select array_agg(k) into v_keys from jsonb_object_keys(new.props) as k;

    -- 隐私红名单先判（reason 更准）；normalize 成小写再比，`userId` 也算命中。
    select array_agg(k) into v_forbidden
    from unnest(v_keys) as k
    where lower(k) = any (public.telemetry_forbidden_props());

    if coalesce(array_length(v_forbidden, 1), 0) > 0 then
      perform public.telemetry_record_rejection(
        new.event_name, 'privacy_forbidden_key', jsonb_build_object('keys', to_jsonb(v_forbidden)));
      return null;
    end if;

    -- 未知键：不在本事件白名单里
    select array_agg(k) into v_unknown
    from unnest(v_keys) as k
    where not (k = any (v_allowed));

    if coalesce(array_length(v_unknown, 1), 0) > 0 then
      perform public.telemetry_record_rejection(
        new.event_name, 'props_key_not_allowed', jsonb_build_object('keys', to_jsonb(v_unknown)));
      return null;
    end if;
  end if;

  -- ⑤ 值域：枚举型按键比对，计数型单独判（props 缺省合法，出现则必须合法）
  for v_key, v_value in select e.key, e.value from jsonb_each(coalesce(new.props, '{}'::jsonb)) as e(key, value) loop
    if v_key = 'exercise_count' then
      v_raw := v_value #>> '{}';
      if jsonb_typeof(v_value) <> 'number' or v_raw !~ '^[0-9]{1,3}$' or v_raw::numeric > 500 then
        perform public.telemetry_record_rejection(
          new.event_name, 'props_value_not_allowed',
          jsonb_build_object('key', v_key, 'value', v_raw));
        return null;
      end if;
    else
      v_enum := public.telemetry_event_prop_values(new.event_name, v_key);
      if v_enum is null
         or jsonb_typeof(v_value) <> 'string'
         or not ((v_value #>> '{}') = any (v_enum)) then
        perform public.telemetry_record_rejection(
          new.event_name, 'props_value_not_allowed',
          jsonb_build_object('key', v_key, 'value', v_value));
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
    execute 'revoke all on sequence public.telemetry_rejections_id_seq from authenticated';
    execute 'revoke all on function public.telemetry_known_events() from authenticated';
    execute 'revoke all on function public.telemetry_event_props_allowlist(text) from authenticated';
    execute 'revoke all on function public.telemetry_event_prop_values(text, text) from authenticated';
    execute 'revoke all on function public.telemetry_forbidden_props() from authenticated';
    execute 'revoke all on function public.telemetry_record_rejection(text, text, jsonb) from authenticated';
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
revoke all on function public.telemetry_forbidden_props() from public;
revoke all on function public.telemetry_record_rejection(text, text, jsonb) from public;
revoke all on function public.telemetry_purge(integer) from public;

-- ── 9. 自检（执行后可在 SQL Editor 直接跑，确认口径） ────────────────────────
--   select enabled from public.telemetry_config;                                                  -- 必须是 false
--   select polname, polcmd from pg_policy where polrelid = 'public.telemetry_events'::regclass;   -- 只应有 insert（polcmd = 'a'）
--   select public.telemetry_known_events();                                                       -- 6 个事件名，无 launch
--   select reason, count(*) from public.telemetry_rejections group by 1 order by 2 desc;          -- 拒绝计数
