-- Accounts and sync tests: private data stays private (PRD Phase 3 acceptance).
\set ON_ERROR_STOP 1
begin;

insert into auth.users (id) values
  ('11111111-1111-1111-1111-111111111111'),  -- ash
  ('22222222-2222-2222-2222-222222222222');  -- misty

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

create function pg_temp.as_user(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;

insert into checks values ('profiles created by trigger', (select count(*) from public.profiles where id in
  ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222')) = 2);

-- Ash: username rules ------------------------------------------------------
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;

insert into checks values ('claim username', public.claim_username('  Ash_K ') = 'ash_k');
do $$ begin
  begin perform public.claim_username('misty'); raise exception 'changed too soon';
  exception when sqlstate 'P0001' then
    if sqlerrm not like 'You can change your username again%' then raise; end if;
  end;
end $$;
insert into checks values ('username change rate limited', true);

-- Ash builds a binder with a page.
insert into checks values ('sync binder', public.sync_binder('{
  "id": "aaaaaaaa-0000-0000-0000-000000000001", "title": "Beasts", "defaultLayout": "pocket9",
  "sortOrder": 0, "updatedAt": "2026-12-09T10:00:00Z"}'::jsonb) = 'saved');
insert into checks values ('sync page', public.sync_page('{
  "id": "bbbbbbbb-0000-0000-0000-000000000001", "binderId": "aaaaaaaa-0000-0000-0000-000000000001",
  "title": "Entei page", "tags": ["entei"], "sortOrder": 0, "updatedAt": "2026-12-09T10:00:00Z",
  "grid": {"layout": "pocket4", "slots": [
    {"card": {"id": "neo3-6", "name": "Entei", "setName": "Neo Revelation", "number": "6", "language": "en"}, "state": "owned"},
    {"card": null, "state": "empty"},
    {"card": {"id": "x", "name": "Raikou", "setName": "S", "number": "1", "language": "en"}, "state": "empty"},
    {"card": null, "state": "empty"}]}}'::jsonb) = 'saved');
insert into checks values ('slots written', (select count(*) from public.slots) = 4);
insert into checks values ('card with empty state becomes wanted',
  (select state from public.slots where position = 2) = 'wanted');
insert into checks values ('older write is stale', public.sync_binder('{
  "id": "aaaaaaaa-0000-0000-0000-000000000001", "title": "Old title", "updatedAt": "2026-12-09T09:00:00Z"}'::jsonb) = 'stale');
insert into checks values ('stale write ignored', (select title from public.binders) = 'Beasts');
insert into checks values ('my_changes returns grid',
  (public.my_changes()->'pages'->0->'grid'->'slots'->0->'card'->>'name') = 'Entei');

-- Ash cannot publish by writing visibility or counters directly.
do $$ begin
  begin
    update public.pages set visibility = 'public';
    raise exception 'client set visibility';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.pages set save_count = 999;
    raise exception 'client set save_count';
  exception when insufficient_privilege then null;
  end;
end $$;
insert into checks values ('visibility and counters not client-writable', true);
reset role;

-- Misty: can't see, edit or hijack Ash's private data -----------------------
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('other user sees no binders', (select count(*) from public.binders) = 0);
insert into checks values ('other user sees no private pages', (select count(*) from public.pages) = 0);
insert into checks values ('other user sees no private slots', (select count(*) from public.slots) = 0);
insert into checks values ('other user changes exclude ash', public.my_changes()->'pages' = '[]'::jsonb);
insert into checks values ('other user cannot read is_pro', not has_column_privilege('public.profiles', 'is_pro', 'select'));
insert into checks values ('username taken', public.username_problem('ash_k', auth.uid()) = 'That username is taken.');
insert into checks values ('impersonation blocked', public.username_problem('pokemon_official') = 'That username isn''t allowed.');
insert into checks values ('format enforced', public.username_problem('a!') like 'Use 3-30%');
insert into checks select 'username allowed: ' || name, public.username_problem(name) is null
  from unnest(array['ash', 'ash.k', 'a.s.h', '_ash_', '__ash', 'ash._k', '123', repeat('a', 30)]) name;
insert into checks select 'username refused: ' || name, public.username_problem(name) like 'Use 3-30%'
  from unnest(array['', 'ab', repeat('a', 31), 'ash k', 'ash-k', 'Ash', 'ashé']) name;
insert into checks select 'period misplaced: ' || name, public.username_problem(name) like 'A username can''t start or end%'
  from unnest(array['.ash', 'ash.', 'ash..k', '...']) name;
insert into checks values ('periods do not hide a blocked word', public.username_problem('poke.mon_fan') = 'That username isn''t allowed.');
insert into checks values ('claim username with a period', public.claim_username('Misty.W') = 'misty.w');
insert into checks values ('creator found by username with a period', public.creator_profile('Misty.W')->>'username' = 'misty.w');

do $$ begin
  begin
    perform public.sync_binder('{"id": "aaaaaaaa-0000-0000-0000-000000000001", "title": "Mine now", "updatedAt": "2030-01-01T00:00:00Z"}'::jsonb);
    raise exception 'overwrote another user''s binder';
  exception when insufficient_privilege or unique_violation then null;
    when others then if sqlerrm not like '%row-level security%' then raise; end if;
  end;
  begin
    perform public.sync_binder('{"id": "aaaaaaaa-0000-0000-0000-000000000002", "title": "Mine", "updatedAt": "2026-12-09T10:00:00Z"}'::jsonb);
    perform public.sync_page('{"id": "bbbbbbbb-0000-0000-0000-000000000009", "binderId": "aaaaaaaa-0000-0000-0000-000000000001",
      "title": "Sneaky", "grid": {"layout": "pocket4", "slots": []}}'::jsonb);
    raise exception 'added a page to another user''s binder';
  exception when others then if sqlerrm not like '%row-level security%' then raise; end if;
  end;
  perform public.delete_synced('binder', 'aaaaaaaa-0000-0000-0000-000000000001');
end $$;
reset role;
insert into checks values ('other user cannot delete', (select deleted_at from public.binders where id = 'aaaaaaaa-0000-0000-0000-000000000001') is null);
insert into checks values ('ash binder untouched', (select title from public.binders where id = 'aaaaaaaa-0000-0000-0000-000000000001') = 'Beasts');

-- Anonymous: nothing private -------------------------------------------------
set local role anon;
insert into checks values ('anon sees no private pages', (select count(*) from public.pages) = 0);
insert into checks values ('anon sees usernames', exists (select username from public.profiles where username = 'ash_k'));
reset role;

-- A public page (set by the service role until publishing ships) is visible,
-- except to someone who blocked its creator.
update public.pages set visibility = 'public', published_at = now() where id = 'bbbbbbbb-0000-0000-0000-000000000001';
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('public page visible', (select count(*) from public.pages) = 1);
insert into checks values ('public slots visible', (select count(*) from public.slots) = 4);
insert into public.blocks (blocker_id, blocked_id) values (auth.uid(), '11111111-1111-1111-1111-111111111111');
insert into checks values ('blocked creator hidden', (select count(*) from public.pages) = 0);
reset role;

-- Ash: soft delete and account deletion ------------------------------------
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
select public.delete_synced('page', 'bbbbbbbb-0000-0000-0000-000000000001');
insert into checks values ('soft delete is a tombstone',
  (public.my_changes()->'pages'->0->>'deletedAt') is not null);
select public.delete_my_account();
reset role;
insert into checks values ('account deletion cascades',
  not exists (select 1 from public.profiles where id = '11111111-1111-1111-1111-111111111111')
  and not exists (select 1 from public.binders where owner_id = '11111111-1111-1111-1111-111111111111')
  and not exists (select 1 from public.pages where owner_id = '11111111-1111-1111-1111-111111111111'));

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;

rollback;
