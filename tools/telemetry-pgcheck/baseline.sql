-- 本地验证用的「Supabase 基线」：PGlite 是一台干净 Postgres，没有 Supabase 预置的
-- auth schema / 角色 / storage schema。迁移里引用了 auth.uid()、并向 anon/authenticated/
-- service_role 授权，这些都得先存在，否则 create policy ... to authenticated 会直接报错。
--
-- 只用于 tools/telemetry-pgcheck/run.mjs 的本地验证，**不是**部署迁移，也不要拿去线上执行。

create schema if not exists auth;

create table if not exists auth.users (
  id    uuid primary key,
  email text
);

-- 与 Supabase 同语义：从请求的 JWT claims 里取 sub。
-- 注意必须显式 ::uuid，否则 Postgres 会报 42P13 return type mismatch。
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')::uuid
$$;

create schema if not exists storage;
create table if not exists storage.buckets (
  id     text primary key,
  name   text,
  public boolean
);

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    create role service_role nologin bypassrls;
  end if;
end $$;

grant usage on schema public, auth, storage to anon, authenticated, service_role;
grant execute on function auth.uid() to anon, authenticated, service_role;
