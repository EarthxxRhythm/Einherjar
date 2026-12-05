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
-- 两条路径，同一套校验（都走下面的行级守卫，不存在「第二份规则」）：
--
-- ① 单条（简单，推荐先用这条）
--   POST {SUPABASE_URL}/rest/v1/telemetry_events
--   apikey: <publishable key>
--   Authorization: Bearer <登录态 access_token>        -- 匿名不带 → 401
--   Content-Type: application/json
--   Prefer: return=minimal
--   体：单条对象
--     {"event_name":"plan_enabled","occurred_at":"2026-12-05T09:12:33Z",
--      "install_id":"8f3c1d2e9a7b4c60","platform":"harmony","app_version":"1.0.0",
--      "props":{"source":"preset"}}
--   码：201 已收下（开关关闭时也是 201，但不落库，用 dropped 语义見下）/ 401 无 token 或匿名 /
--       400 + {"code":"P0001","message":"telemetry_reject:<reason>"} 非法载荷 /
--       400 + 23502/23514/22P02 结构兜底
--   → 单条时 accepted/rejected 由状态码就能确定：201 = accepted 1 / rejected 0；
--     400 = accepted 0 / rejected 1（reason 在 message 里）。客户端立即知道自己被拒了。
--
-- ② 批量（客户端要一次发多条的，走这个 RPC；单条也能用）
--   POST {SUPABASE_URL}/rest/v1/rpc/telemetry_ingest
--   同上的 apikey / Authorization / Content-Type
--   体：{"p_events":[ {事件对象}, {事件对象} ]}     -- 上限 50 条，单条 > 4KB 拒绝
--   码：200 + {"accepted":2,"rejected":3,"dropped":0,"reasons":{"props_key_not_allowed":2,...}}
--       accepted = 真正落库条数，rejected = 校验拒绝条数，dropped = 开关关闭时未落库条数（不是错误）
--       401 无 token / 匿名（函数先查 auth.uid()）
--   为什么用 RPC 而不是直写数组：直写数组时一条非法就整批 400，合法事件一起丢；
--   RPC 内部逐条 savepoint，坏行只算 rejected，好行照落，并在同一事务里把拒绝计数写进
--   telemetry_rejections（可运维查询）。
--
-- ── 非法载荷 = 硬拒（不是静默丢）────────────────────────────────────────────
-- 事件名不在清单、props 键不在白名单、值越界、类型不对、大小写变形（如 Plan_Enabled）
-- 一律 RAISE，整行不落库，客户端拿到 400。reason 取值：
--   event_name_not_allowed / platform_not_allowed / install_id_invalid /
--   app_version_invalid / occurred_at_out_of_range / props_not_object /
--   privacy_forbidden_key / props_key_not_allowed / props_value_not_allowed
-- 批量路径由 RPC 逐条捕获这些拒绝并汇总成 accepted/rejected/reasons（见上）。
-- ⚠ 单条直写被拒时，同一事务内的计数会一起回滚：这条路径的拒绝量只能从
--   Postgres / PostgREST 日志数（前缀 `telemetry_reject:`，命令见 server/deploy/README.md）。
--   批量 RPC 的拒绝计数会落 telemetry_rejections 表（那是独立事务，不会被回滚）。
--
-- ── detail 只放形状，不放进来的值 ─────────────────────────────────────────
-- 拒绝详情的 detail 里只允许：键名、字段长度、jsonb 类型、时间戳。
-- **永远不存客户端的文本值**——一个写错的客户端可能把手机号发进 `method` 或 `event_name`，
-- 把它原样写进拒绝表就等于「在隐私校验分支里把隐私数据收了下来」。
-- （tools/check-telemetry-sql.test.mjs 会用静态断言盯住这条）
--
-- ── 隐私红线（改动本文件前先读这一节，review checklist 逐条对照）───────────────
-- props 白名单之外的一切键一律硬拒。以下载荷**永久禁止**：
--   userId / user_id / uid、phone、email、nickname、height、weight、bodyFat、
--   measurements、planId、plan_id、sessionId、session_id、weight_kg、reps、sets、
--   duration、任何系统设备标识（OAID/AAID/UDID/deviceId）、任何自由文本（notes/query/…）。
--   planId / sessionId 同样禁止——它们能把事件与「某个用户的某次训练内容」关联起来。
-- install_id 是每次安装随机生成的一次性标识，不是 OAID/AAID/UDID/deviceId；
--   **它从不与任何用户标识一起发送、存储或关联**：本表没有 user_id 列，触发器不写
--   auth.uid()，库内没有 install_id → user 的映射表/视图/外键。将来若要关联，先报备。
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
-- 关闭时 BEFORE INSERT 触发器直接 RETURN NULL：客户端写入返回 201 但不落库。
-- 注意：开关关闭是**产品开关**，不是非法载荷——不能报错，否则客户端会把每次埋点
-- 当失败重试，刷爆日志。代码可发、数据不采；放开开关前必须先拿到用户对隐私政策改动的签认。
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
  -- 兜底约束：触发器先做白名单与值域判定，这里是绕过触发器的写入路径（表 owner 直灌）的最后一道。
  constraint telemetry_events_install_id_shape check (install_id ~ '^[A-Za-z0-9_-]{8,64}$'),
  constraint telemetry_events_platform_allowed check (platform in ('harmony', 'android')),
  constraint telemetry_events_app_version_shape check (app_version ~ '^[A-Za-z0-9._+-]{1,32}$'),
  constraint telemetry_events_props_is_object check (props is null or jsonb_typeof(props) = 'object')
);

create index if not exists idx_telemetry_events_name_occurred
  on public.telemetry_events (event_name, occurred_at desc);
create index if not exists idx_telemetry_events_install
  on public.telemetry_events (install_id);

-- ── 3. 白名单（单一事实源；tools/check-telemetry-sql.test.mjs 盯着它与双端目录一致）─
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

-- 枚举型 props 的合法值；整数型（exercise_count）不在此表，由守卫单独判形状。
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

-- 隐私红名单：命中即硬拒（比「未知键」更早判，给出更准确的 reason）。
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

-- ── 4. 硬拒（唯一出口） ─────────────────────────────────────────────────────
-- 为什么统一走一个函数：reason 前缀与 SQLSTATE 只在这里定义一次，日志观测口径与
-- 客户端 400 的 message 才不会漂。detail 只放键名/形状，不回显 props 的值（可能是隐私）。
create or replace function public.telemetry_reject(p_reason text, p_detail jsonb default null)
returns void
language plpgsql
set search_path = public, pg_temp
as $$
begin
  raise exception using
    errcode = 'P0001',
    message = 'telemetry_reject:' || p_reason,
    detail  = coalesce(p_detail::text, '');
end;
$$;

-- ── 5. 入口守卫：开关 → 事件名 → 基础形状 → props ───────────────────────────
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

  -- ① 总开关：关闭时**静默成功但不落库**（产品开关，不是非法载荷，不能报错）。
  select enabled into v_enabled from public.telemetry_config where singleton;
  if v_enabled is not true then
    return null;
  end if;

  -- ② 事件名白名单（严格区分大小写，不做归一化；也挡住了 launch）
  v_allowed := public.telemetry_event_props_allowlist(new.event_name);
  if v_allowed is null then
    -- detail 只留长度：非法事件名可能是一个写错的客户端塞进来的手机号/邮箱
    perform public.telemetry_reject(
      'event_name_not_allowed',
      jsonb_build_object('event_name_length', length(new.event_name)));
    return null;
  end if;

  -- ③ 基础字段形状
  if new.platform is null or new.platform not in ('harmony', 'android') then
    perform public.telemetry_reject(
      'platform_not_allowed', jsonb_build_object('platform_length', length(new.platform)));
    return null;
  end if;

  if new.install_id is null or new.install_id !~ '^[A-Za-z0-9_-]{8,64}$' then
    perform public.telemetry_reject(
      'install_id_invalid', jsonb_build_object('install_id_length', length(new.install_id)));
    return null;
  end if;

  if new.app_version is null or new.app_version !~ '^[A-Za-z0-9._+-]{1,32}$' then
    perform public.telemetry_reject(
      'app_version_invalid', jsonb_build_object('app_version_length', length(new.app_version)));
    return null;
  end if;

  -- 客户端时间：允许离线补报 30 天，向前最多容忍 1 天时钟漂移。
  if new.occurred_at is null
     or new.occurred_at < now() - interval '30 days'
     or new.occurred_at > now() + interval '1 day' then
    perform public.telemetry_reject(
      'occurred_at_out_of_range', jsonb_build_object('occurred_at', new.occurred_at));
    return null;
  end if;

  -- ④ props 必须是对象
  if new.props is not null and jsonb_typeof(new.props) <> 'object' then
    perform public.telemetry_reject(
      'props_not_object', jsonb_build_object('props_type', jsonb_typeof(new.props)));
    return null;
  end if;

  if new.props is not null and new.props <> '{}'::jsonb then
    select array_agg(k) into v_keys from jsonb_object_keys(new.props) as k;

    -- 隐私红名单先判（reason 更准）；归一成小写再比，`userId` 也算命中。
    select array_agg(k) into v_forbidden
    from unnest(v_keys) as k
    where lower(k) = any (public.telemetry_forbidden_props());

    if coalesce(array_length(v_forbidden, 1), 0) > 0 then
      perform public.telemetry_reject(
        'privacy_forbidden_key', jsonb_build_object('keys', to_jsonb(v_forbidden)));
      return null;
    end if;

    -- 未知键：不在本事件白名单里
    select array_agg(k) into v_unknown
    from unnest(v_keys) as k
    where not (k = any (v_allowed));

    if coalesce(array_length(v_unknown, 1), 0) > 0 then
      perform public.telemetry_reject(
        'props_key_not_allowed', jsonb_build_object('keys', to_jsonb(v_unknown)));
      return null;
    end if;
  end if;

  -- ⑤ 值域：枚举型按键比对，计数型单独判（props 缺省合法，出现则必须合法）
  for v_key, v_value in select e.key, e.value from jsonb_each(coalesce(new.props, '{}'::jsonb)) as e(key, value) loop
    if v_key = 'exercise_count' then
      v_raw := v_value #>> '{}';
      if jsonb_typeof(v_value) <> 'number' or v_raw !~ '^[0-9]{1,3}$' or v_raw::numeric > 500 then
        perform public.telemetry_reject(
          'props_value_not_allowed',
          jsonb_build_object('key', v_key, 'type', jsonb_typeof(v_value),
                             'value_length', length(v_raw)));
        return null;
      end if;
    else
      v_enum := public.telemetry_event_prop_values(new.event_name, v_key);
      if v_enum is null
         or jsonb_typeof(v_value) <> 'string'
         or not ((v_value #>> '{}') = any (v_enum)) then
        perform public.telemetry_reject(
          'props_value_not_allowed',
          jsonb_build_object('key', v_key, 'type', jsonb_typeof(v_value),
                             'value_length', length(v_value #>> '{}')));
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

-- ── 6. 拒绝计数（只给批量 RPC 用；只存 reason + 条数，不存任何客户端值）───────
-- 为什么单条直写不记这里：单条被拒时整条 INSERT 报错，本事务内的 INSERT 也会一起回滚，
-- 写进去只会是假数据。批量 RPC 把每条放进 savepoint，失败只回滚那一条，外层事务照常提交，
-- 所以那里的计数是真的。
create table if not exists public.telemetry_rejections (
  id          bigserial primary key,
  reason      text not null,
  event_count integer not null check (event_count > 0),
  reported_at timestamptz not null default now()
);

create index if not exists idx_telemetry_rejections_reason
  on public.telemetry_rejections (reason, reported_at desc);

alter table public.telemetry_rejections enable row level security;
-- 不建任何策略：拒绝计数是运维面数据，只给 service_role / 后台看。

-- ── 7. 批量入口（可选路径；与单条直写共用同一个行级守卫，不存在第二份校验规则）──
-- 逐条 savepoint：一条非法只让它自己 failed，好行照落；返回 accepted / rejected / dropped / reasons。
-- dropped = 开关关闭时被静默丢掉的条数（不是错误，客户端不该重试）。
create or replace function public.telemetry_ingest(p_events jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_total    integer;
  v_rows     integer;
  v_event    jsonb;
  v_reason   text;
  v_accepted integer := 0;
  v_dropped  integer := 0;
  v_rejected integer := 0;
  v_reasons  jsonb := '{}'::jsonb;
begin
  if auth.uid() is null then
    raise exception using errcode = '42501', message = 'telemetry_reject:not_authenticated';
  end if;

  if p_events is null or jsonb_typeof(p_events) <> 'array' then
    raise exception using errcode = 'P0001', message = 'telemetry_reject:events_not_array';
  end if;

  v_total := jsonb_array_length(p_events);
  if v_total > 50 then
    raise exception using errcode = 'P0001', message = 'telemetry_reject:batch_too_large';
  end if;

  for v_event in select * from jsonb_array_elements(p_events) loop
    begin
      -- 单条载荷上限：埋点都是小对象，4KB 以上的东西不是埋点
      if v_event is null
         or jsonb_typeof(v_event) <> 'object'
         or octet_length(v_event::text) > 4096 then
        raise exception using errcode = 'P0001', message = 'telemetry_reject:payload_too_large';
      end if;

      insert into public.telemetry_events (event_name, occurred_at, install_id, platform, app_version, props)
      values (
        v_event ->> 'event_name',
        (v_event ->> 'occurred_at')::timestamptz,
        v_event ->> 'install_id',
        v_event ->> 'platform',
        v_event ->> 'app_version',
        case when v_event ? 'props' then v_event -> 'props' else null end
      );

      get diagnostics v_rows = row_count;
      if v_rows = 0 then
        v_dropped := v_dropped + 1;   -- 开关关闭，守卫静默丢行
      else
        v_accepted := v_accepted + 1;
      end if;
    exception when others then
      -- 只认自己的拒绝前缀；其余（类型转换失败等）统一归 payload_invalid，绝不冒泡整批失败
      v_reason := coalesce(substring(sqlerrm from '^telemetry_reject:([a-z_]+)'), 'payload_invalid');
      v_rejected := v_rejected + 1;
      v_reasons := jsonb_set(
        v_reasons,
        array[v_reason],
        to_jsonb(coalesce((v_reasons ->> v_reason)::integer, 0) + 1),
        true
      );
    end;
  end loop;

  -- 计数落库（reason + 条数；不存任何客户端值）
  if v_rejected > 0 then
    insert into public.telemetry_rejections (reason, event_count)
    select key, (value #>> '{}')::integer
    from jsonb_each(v_reasons);
  end if;

  return jsonb_build_object(
    'accepted', v_accepted,
    'rejected', v_rejected,
    'dropped', v_dropped,
    'reasons', v_reasons
  );
end;
$$;

-- ── 8. 保留期清理（180 天；当前手动，见文件头） ─────────────────────────────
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
  where reported_at < now() - make_interval(days => v_keep);

  return v_deleted;
end;
$$;

-- ── 9. 权限收口 ─────────────────────────────────────────────────────────────
alter table public.telemetry_events enable row level security;

-- 先收回 PUBLIC 的默认权限（Postgres 对新建表默认给 PUBLIC 部分权限，Supabase 另有默认 grant）
revoke all on public.telemetry_events from public;
revoke all on public.telemetry_config from public;
revoke all on public.telemetry_rejections from public;
revoke all on sequence public.telemetry_rejections_id_seq from public;
revoke all on function public.telemetry_ingest(jsonb) from public;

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
    execute 'revoke all on function public.telemetry_ingest(jsonb) from anon';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'grant insert on public.telemetry_events to authenticated';
    execute 'revoke select, update, delete, truncate, references, trigger on public.telemetry_events from authenticated';
    execute 'revoke all on public.telemetry_config from authenticated';
    execute 'revoke all on public.telemetry_rejections from authenticated';
    execute 'grant execute on function public.telemetry_ingest(jsonb) to authenticated';
    execute 'revoke all on function public.telemetry_known_events() from authenticated';
    execute 'revoke all on function public.telemetry_event_props_allowlist(text) from authenticated';
    execute 'revoke all on function public.telemetry_event_prop_values(text, text) from authenticated';
    execute 'revoke all on function public.telemetry_forbidden_props() from authenticated';
    execute 'revoke all on function public.telemetry_reject(text, jsonb) from authenticated';
    execute 'revoke all on function public.telemetry_purge(integer) from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant select, insert, update, delete on public.telemetry_events to service_role';
    execute 'grant select, update on public.telemetry_config to service_role';
    execute 'grant select on public.telemetry_rejections to service_role';
    execute 'grant usage, select on sequence public.telemetry_rejections_id_seq to service_role';
    execute 'grant execute on function public.telemetry_ingest(jsonb) to service_role';
    execute 'grant execute on function public.telemetry_purge(integer) to service_role';
  end if;
end;
$$;

-- 默认 PUBLIC 的执行权也收回（create function 默认 grant execute to public）
revoke all on function public.telemetry_known_events() from public;
revoke all on function public.telemetry_event_props_allowlist(text) from public;
revoke all on function public.telemetry_event_prop_values(text, text) from public;
revoke all on function public.telemetry_forbidden_props() from public;
revoke all on function public.telemetry_reject(text, jsonb) from public;
revoke all on function public.telemetry_purge(integer) from public;
revoke all on function public.telemetry_ingest(jsonb) from public;

-- ── 10. 自检（执行后可在 SQL Editor 直接跑，确认口径） ────────────────────────
--   select enabled from public.telemetry_config;                                                  -- 必须是 false
--   select polname, polcmd from pg_policy where polrelid = 'public.telemetry_events'::regclass;   -- 只应有 insert（polcmd = 'a'）
--   select public.telemetry_known_events();                                                       -- 6 个事件名，无 launch
--   -- 批量入口回执（accepted / rejected / dropped / reasons）
--   -- select public.telemetry_ingest('[{"event_name":"review_viewed","occurred_at":"2026-12-05T00:00:00Z","install_id":"probe-install-0001","platform":"harmony","app_version":"1.0.0"}]'::jsonb);
--   -- 拒绝计数（只含批量路径；迁移全量值见 server/deploy/README.md）
--   -- select reason, sum(event_count) from public.telemetry_rejections where reported_at > now() - interval '24 hours' group by 1 order by 2 desc;
--   -- 单条硬拒自测（会报错，报错内容即为观测口径；执行前先确认开关已开）
--   -- insert into public.telemetry_events (event_name, occurred_at, install_id, platform, app_version)
--   --   values ('launch', now(), 'probe-install-0001', 'harmony', '1.0.0');
--   --   期望：ERROR: telemetry_reject:event_name_not_allowed
