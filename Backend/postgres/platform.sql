-- What a Supabase database provides before any migration runs, for plain
-- PostgreSQL 17 (RDS on AWS, CI, local). Apply once to a new database, as the
-- same user that will run the migrations, before
-- Backend/supabase/migrations/*.sql. Never apply it to Supabase. Safe to run
-- again.
--
-- Sign-in is Cognito. PostgREST verifies the access token, switches to the
-- token's role and puts its claims in request.jwt.claims. The user id is the
-- token's sub (a UUID), so auth.users.id is the Cognito sub; there is no
-- mapping table.

-- Roles ---------------------------------------------------------------------
-- anon: no token. authenticated: a signed-in user. service_role: the ingest
-- Lambdas and other trusted server code. authenticator: the login role
-- PostgREST connects as; it can only switch to the three above. The infra
-- gives it a password and LOGIN (alter role authenticator login password ...).
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin noinherit; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin noinherit; end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    begin
      create role service_role nologin noinherit bypassrls;
    exception when insufficient_privilege then
      -- Only where the migrating user can't grant BYPASSRLS. service_role
      -- writes through security definer functions, so this costs nothing yet.
      create role service_role nologin noinherit;
      raise notice 'service_role created without BYPASSRLS';
    end;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticator') then create role authenticator nologin noinherit; end if;
end $$;
grant anon, authenticated, service_role to authenticator;

grant usage on schema public to anon, authenticated, service_role;

-- service_role gets what Supabase gives it: everything in public, including
-- objects later migrations create (the ingest jobs read card_sets directly).
-- anon and authenticated get only what the migrations grant them.
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant all on all routines in schema public to service_role;
alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;
alter default privileges in schema public grant all on routines to service_role;

-- auth schema ---------------------------------------------------------------
create schema if not exists auth;
grant usage on schema auth to anon, authenticated, service_role;

-- One row per person who has signed in. id is the Cognito sub. Profiles,
-- binders and the rest cascade from it, as they did from Supabase's table.
create table if not exists auth.users (
  id uuid primary key,
  email text,
  created_at timestamptz not null default now()
);
revoke all on auth.users from public, anon, authenticated;
grant select, insert, update, delete on auth.users to service_role;

-- The signed-in user's id, or null. Same contract as Supabase's auth.uid().
create or replace function auth.uid() returns uuid
language sql stable
set search_path = ''
as $$
  select nullif(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub', '')::uuid
$$;
grant execute on function auth.uid() to anon, authenticated, service_role;

-- PostgREST db-pre-request hook (set db-pre-request = "auth.ensure_user").
-- Runs before every API request. The first time a signed-in sub is seen it
-- adds the auth.users row, and the on_auth_user_created trigger adds the
-- profile, so the profile exists from the first sign-in on. Read-only
-- requests (GET) can't write, so they skip it; the app's first write is an
-- RPC POST, which creates the row.
create or replace function auth.ensure_user() returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
  me uuid := auth.uid();
begin
  if me is null
     or current_setting('role') <> 'authenticated'
     or current_setting('transaction_read_only') = 'on'
     or exists (select 1 from auth.users where id = me) then
    return;
  end if;
  insert into auth.users (id, email) values (me, claims ->> 'email')
  on conflict (id) do nothing;
end;
$$;
revoke all on function auth.ensure_user() from public;
grant execute on function auth.ensure_user() to anon, authenticated, service_role;
