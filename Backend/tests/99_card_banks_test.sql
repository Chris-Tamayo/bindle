-- Card banks: backed up, private to their owner, and an owned card is never
-- lost when two devices change the same bank.
\set ON_ERROR_STOP 1
begin;
insert into auth.users (id) values
  ('99999999-9999-9999-9999-999999999991'), ('99999999-9999-9999-9999-999999999992');
create temp table checks (name text, ok boolean);
grant insert, select on checks to authenticated, anon;

-- One change to card `key` in the binder's bank, `minute` minutes past ten.
create function pg_temp.push(key text, minute integer, extra jsonb default '{}',
    bank uuid default '99999999-0000-0000-0000-000000000001') returns text language sql as $$
  select public.sync_card_bank(jsonb_build_object('bankId', bank, 'cards', jsonb_build_array(jsonb_build_object(
    'key', key, 'position', 0, 'editedAt', timestamptz '2026-12-09T10:00:00Z' + make_interval(mins => minute),
    'card', jsonb_build_object('id', key, 'name', key)) || extra)))
$$;
create function pg_temp.kept(k text) returns text language sql as $$
  select case when (c->>'removed')::boolean then 'removed' when (c->>'owned')::boolean then 'owned' else 'wanted' end
  from jsonb_array_elements(public.my_card_banks()->'cards') c where c->>'key' = k
$$;

select set_config('request.jwt.claims', '{"sub": "99999999-9999-9999-9999-999999999991", "role": "authenticated"}', true);
set local role authenticated;
select public.claim_username('bank_owner');
select public.sync_binder('{"id": "99999999-0000-0000-0000-000000000001", "title": "Home",
  "defaultLayout": "pocket4", "sortOrder": 0, "updatedAt": "2026-12-09T10:00:00Z"}'::jsonb);
select public.sync_page('{"id": "99999999-0000-0000-0000-000000000002", "title": "Loose",
  "updatedAt": "2026-12-09T10:00:00Z", "grid": {"layout": "pocket4", "slots": []}}'::jsonb);

insert into checks values ('a bank saves', pg_temp.push('a', 1, '{"owned": true}') = 'saved');
insert into checks values ('a loose page has one too',
  pg_temp.push('loose', 1, '{}', '99999999-0000-0000-0000-000000000002') = 'saved');
insert into checks values ('it comes back', pg_temp.kept('a') = 'owned' and pg_temp.kept('loose') = 'wanted');
insert into checks values ('with its card', (select c->'card'->>'name' = 'a'
  from jsonb_array_elements(public.my_card_banks()->'cards') c where c->>'key' = 'a'));
insert into checks values ('an unknown bank is gone',
  pg_temp.push('a', 1, '{}', '99999999-0000-0000-0000-000000000009') = 'gone');

-- Two devices.
select pg_temp.push('a', 5, '{"removed": true}');
insert into checks values ('a removal that didn''t know it was owned loses', pg_temp.kept('a') = 'owned');
select pg_temp.push('a', 6, '{"owned": false}');
insert into checks values ('so does marking it wanted', pg_temp.kept('a') = 'owned');
select pg_temp.push('a', 0, '{"removed": true, "knewOwned": true}');
insert into checks values ('and an older removal', pg_temp.kept('a') = 'owned');
select pg_temp.push('a', 7, '{"removed": true, "knewOwned": true}');
insert into checks values ('a later removal on purpose wins', pg_temp.kept('a') = 'removed');
select pg_temp.push('a', 6, '{"owned": true}');
insert into checks values ('and an older edit doesn''t bring it back', pg_temp.kept('a') = 'removed');
select pg_temp.push('a', 8, '{"owned": true}');
insert into checks values ('putting it back later does', pg_temp.kept('a') = 'owned');
select pg_temp.push('b', 3);
select pg_temp.push('b', 9, '{"removed": true}');
insert into checks values ('a wanted card can be removed', pg_temp.kept('b') = 'removed');
select pg_temp.push('b', 4, '{"owned": true}');
insert into checks values ('unless another device owned it', pg_temp.kept('b') = 'owned');
select pg_temp.push('c', 3, '{"owned": true}');
select pg_temp.push('c', 3, '{"removed": true, "knewOwned": true}');
insert into checks values ('a tie keeps the owned card', pg_temp.kept('c') = 'owned');
select pg_temp.push('d', 60 * 24 * 3650, '{"owned": true}');
select pg_temp.push('d', 60 * 24 * 3650, '{"removed": true, "knewOwned": true}');
insert into checks values ('a clock ahead doesn''t block later changes', pg_temp.kept('d') = 'removed');
insert into checks values ('a runaway bank stops', (select public.sync_card_bank(jsonb_build_object(
  'bankId', '99999999-0000-0000-0000-000000000001', 'cards', jsonb_agg(jsonb_build_object(
    'key', 'n' || n, 'card', '{}'::jsonb, 'editedAt', now())))) from generate_series(1, 2001) n) = 'full');
insert into checks values ('later pulls are only what changed',
  jsonb_array_length(public.my_card_banks(now() + interval '1 hour')->'cards') = 0);

-- Nobody else.
do $$ begin
  perform * from public.card_bank_cards;
  insert into checks values ('the table is closed to its owner''s API calls', false);
exception when insufficient_privilege then null; end $$;
select set_config('request.jwt.claims', '{"sub": "99999999-9999-9999-9999-999999999992", "role": "authenticated"}', true);
select public.claim_username('bank_other');
insert into checks values ('others see nothing', public.my_card_banks()->'cards' = '[]'::jsonb);
insert into checks values ('others can''t write', pg_temp.push('a', 50, '{"removed": true, "knewOwned": true}') = 'gone');
do $$ begin
  perform * from public.card_bank_cards;
  insert into checks values ('the table is closed to others', false);
exception when insufficient_privilege then null; end $$;
do $$ begin
  perform public.owns_card_bank('99999999-0000-0000-0000-000000000001');
  insert into checks values ('the helper is closed', false);
exception when insufficient_privilege then null; end $$;
reset role;
select set_config('request.jwt.claims', '', true);
set local role anon;
do $$ begin
  perform public.my_card_banks();
  insert into checks values ('signed out can''t read', false);
exception when insufficient_privilege then null; end $$;
do $$ begin
  perform public.sync_card_bank('{}'::jsonb);
  insert into checks values ('signed out can''t write', false);
exception when insufficient_privilege then null; end $$;
do $$ begin
  perform * from public.card_bank_cards;
  insert into checks values ('the table is closed signed out', false);
exception when insufficient_privilege then null; end $$;
reset role;

-- Deleting the binder takes its bank along.
select set_config('request.jwt.claims', '{"sub": "99999999-9999-9999-9999-999999999991", "role": "authenticated"}', true);
set local role authenticated;
insert into checks values ('still the owner''s', pg_temp.kept('a') = 'owned');
select public.delete_synced('binder', '99999999-0000-0000-0000-000000000001', '2027-01-09T10:00:00Z');
insert into checks values ('a deleted binder''s bank is gone', pg_temp.kept('a') is null
  and pg_temp.push('a', 60) = 'gone' and pg_temp.kept('loose') = 'wanted');
reset role;
delete from auth.users where id = '99999999-9999-9999-9999-999999999991';
insert into checks values ('deleting the account deletes the bank', not exists (select 1 from public.card_bank_cards
  where owner_id = '99999999-9999-9999-9999-999999999991'));
do $$ declare failed text; begin
  select string_agg(name, ', ') into failed from checks where not coalesce(ok, false);
  if failed is not null then raise exception 'failed: %', failed; end if;
end $$;
rollback;
