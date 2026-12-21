-- The plain-Postgres platform (Backend/postgres/platform.sql): auth.uid() from
-- the token's sub, and auth.ensure_user() (PostgREST's pre-request hook)
-- creating the user and profile the first time a signed-in sub calls the API.
-- Runs after the migrations, so the profile trigger exists.
begin;

create function pg_temp.as_user(uid text, r text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', r)::text, true);
$$;

-- No token: no user id, and the hook does nothing.
select set_config('request.jwt.claims', '', true);
set local role anon;
do $$ begin
  assert auth.uid() is null, 'anon has no uid';
  perform auth.ensure_user();
end $$;
reset role;

-- A read-only request (GET) from a new user doesn't write.
select pg_temp.as_user('5a1b2c3d-0000-4000-8000-000000000001', 'authenticated');
set local role authenticated;
do $$ begin
  assert auth.uid() = '5a1b2c3d-0000-4000-8000-000000000001', 'uid is the token sub';
end $$;
savepoint ro;
set local transaction_read_only = on;
select auth.ensure_user();
rollback to savepoint ro;
reset role;
do $$ begin
  assert not exists (select 1 from auth.users where id = '5a1b2c3d-0000-4000-8000-000000000001'), 'GET writes nothing';
end $$;

-- The first write request creates the user and, through the trigger, the profile.
set local role authenticated;
select auth.ensure_user();
select auth.ensure_user();  -- second request: no-op
reset role;
do $$ begin
  assert (select count(*) from auth.users where id = '5a1b2c3d-0000-4000-8000-000000000001') = 1, 'user created once';
  assert exists (select 1 from public.profiles where id = '5a1b2c3d-0000-4000-8000-000000000001'), 'profile created on first sign-in';
end $$;

-- Signed-in users can't read or write auth.users directly.
set local role authenticated;
do $$ begin
  begin
    perform 1 from auth.users;
    assert false, 'authenticated read auth.users';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

-- A token for another role with a sub (e.g. service_role) doesn't create a user.
select pg_temp.as_user('5a1b2c3d-0000-4000-8000-000000000002', 'service_role');
set local role service_role;
select auth.ensure_user();
reset role;
do $$ begin
  assert not exists (select 1 from auth.users where id = '5a1b2c3d-0000-4000-8000-000000000002'), 'service_role creates no user';
end $$;

-- Deleting the account removes the user and cascades the profile.
select pg_temp.as_user('5a1b2c3d-0000-4000-8000-000000000001', 'authenticated');
set local role authenticated;
select public.delete_my_account();
reset role;
do $$ begin
  assert not exists (select 1 from public.profiles where id = '5a1b2c3d-0000-4000-8000-000000000001'), 'profile gone with the account';
end $$;

-- No scheduled job calls out over HTTP or reads Vault.
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    assert not exists (select 1 from cron.job where command ~ '(net\.|vault\.)'), 'no pg_net or Vault jobs';
    assert (select count(*) from cron.job where jobname in ('purge-old-telemetry', 'refresh-set-covers', 'prune-price-history')) = 3, 'SQL-only jobs scheduled';
  end if;
end $$;

rollback;
