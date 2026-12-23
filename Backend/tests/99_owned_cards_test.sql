-- Owned cards: one list per person, private, and the later change wins.
\set ON_ERROR_STOP 1
begin;
insert into auth.users (id) values
  ('98999999-9999-9999-9999-999999999991'), ('98999999-9999-9999-9999-999999999992');
create temp table checks (name text, ok boolean);
grant insert, select on checks to authenticated, anon;

-- One change to card `key`, `minute` minutes past ten.
create function pg_temp.push(key text, minute integer, owned boolean, condition text default null)
returns text language sql as $$
  select public.sync_owned_cards(jsonb_build_object('cards', jsonb_build_array(jsonb_build_object(
    'key', key, 'owned', owned, 'condition', condition,
    'editedAt', timestamptz '2026-12-09T10:00:00Z' + make_interval(mins => minute),
    'card', jsonb_build_object('id', key, 'name', 'Card ' || key)))))
$$;
create function pg_temp.kept(k text) returns jsonb language sql as $$
  select c from jsonb_array_elements(public.my_owned_cards()->'cards') c where c->>'key' = k
$$;
create function pg_temp.owns(k text) returns boolean language sql as $$
  select (pg_temp.kept(k)->>'owned')::boolean
$$;

select set_config('request.jwt.claims', '{"sub": "98999999-9999-9999-9999-999999999991", "role": "authenticated"}', true);
set local role authenticated;
select public.claim_username('cards_owner');

insert into checks values ('an owned card saves', pg_temp.push('a', 1, true, 'LP') = 'saved');
insert into checks values ('and comes back whole', pg_temp.owns('a') and pg_temp.kept('a')->>'condition' = 'LP'
  and pg_temp.kept('a')->'card'->>'name' = 'Card a'
  and (pg_temp.kept('a')->>'editedAt')::timestamptz = '2026-12-09T10:01:00Z');
select pg_temp.push('a', 0, false);
insert into checks values ('an older change loses', pg_temp.owns('a'));
select pg_temp.push('a', 1, false);
insert into checks values ('a tie keeps it owned', pg_temp.owns('a'));
select pg_temp.push('a', 2, false);
insert into checks values ('a later one wins', not pg_temp.owns('a') and pg_temp.kept('a')->'card' = 'null'::jsonb);
select pg_temp.push('a', 1, true);
insert into checks values ('and stays won', not pg_temp.owns('a'));
select pg_temp.push('a', 3, true);
insert into checks values ('owning it again works', pg_temp.owns('a') and pg_temp.kept('a')->'card'->>'id' = 'a');
select pg_temp.push('b', 60 * 24 * 3650, true);
select pg_temp.push('b', 60 * 24 * 3650, false);
insert into checks values ('a clock ahead doesn''t block later changes', not pg_temp.owns('b'));
insert into checks values ('the same card twice in one upload', public.sync_owned_cards('{"cards": [
  {"key": "c", "owned": false, "editedAt": "2026-12-09T10:00:00Z"},
  {"key": "c", "owned": true, "editedAt": "2026-12-09T10:05:00Z", "card": {"id": "c"}}]}'::jsonb) = 'saved'
  and pg_temp.owns('c'));
insert into checks values ('an empty upload is fine', public.sync_owned_cards('{"cards": []}'::jsonb) = 'saved');
insert into checks values ('too much at once stops', (select public.sync_owned_cards(jsonb_build_object('cards',
  jsonb_agg(jsonb_build_object('key', 'n' || n, 'card', '{}'::jsonb, 'owned', true, 'editedAt', now()))))
  from generate_series(1, 2001) n) = 'full');
insert into checks values ('later pulls are only what changed',
  jsonb_array_length(public.my_owned_cards(now() + interval '1 hour')->'cards') = 0);

-- Nobody else.
do $$ begin
  perform * from public.owned_cards;
  insert into checks values ('the table is closed to its owner''s API calls', false);
exception when insufficient_privilege then null; end $$;
select set_config('request.jwt.claims', '{"sub": "98999999-9999-9999-9999-999999999992", "role": "authenticated"}', true);
select public.claim_username('cards_other');
insert into checks values ('others see nothing', public.my_owned_cards()->'cards' = '[]'::jsonb);
select pg_temp.push('a', 50, false);
reset role;
select set_config('request.jwt.claims', '', true);
set local role anon;
do $$ begin
  perform public.my_owned_cards();
  insert into checks values ('signed out can''t read', false);
exception when insufficient_privilege then null; end $$;
do $$ begin
  perform public.sync_owned_cards('{"cards": []}'::jsonb);
  insert into checks values ('signed out can''t write', false);
exception when insufficient_privilege then null; end $$;
do $$ begin
  perform * from public.owned_cards;
  insert into checks values ('the table is closed signed out', false);
exception when insufficient_privilege then null; end $$;
reset role;

select set_config('request.jwt.claims', '{"sub": "98999999-9999-9999-9999-999999999991", "role": "authenticated"}', true);
set local role authenticated;
insert into checks values ('others can''t change mine', pg_temp.owns('a'));
reset role;

-- A lost upload is told what won, even on a later pull.
update public.owned_cards set changed_at = now() - interval '1 day' where owner_id = '98999999-9999-9999-9999-999999999991';
set local role authenticated;
select pg_temp.push('a', 1, false);
insert into checks values ('a losing device hears about it',
  jsonb_array_length(public.my_owned_cards(now())->'cards') = 1);
reset role;

delete from auth.users where id = '98999999-9999-9999-9999-999999999991';
insert into checks values ('deleting the account deletes the list', not exists (select 1 from public.owned_cards
  where owner_id = '98999999-9999-9999-9999-999999999991'));
do $$ declare failed text; begin
  select string_agg(name, ', ') into failed from checks where not coalesce(ok, false);
  if failed is not null then raise exception 'failed: %', failed; end if;
end $$;
rollback;
