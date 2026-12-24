-- Wishlist cards without a page: one list per person, private, last upload wins.
\set ON_ERROR_STOP 1
begin;
insert into auth.users (id) values
  ('97999999-9999-9999-9999-999999999991'), ('97999999-9999-9999-9999-999999999992');
create temp table checks (name text, ok boolean);
grant insert, select on checks to authenticated, anon;

create function pg_temp.push(key text, wanted boolean) returns text language sql as $$
  select public.sync_wishlist_cards(jsonb_build_object('cards', jsonb_build_array(jsonb_build_object(
    'key', key, 'wanted', wanted, 'addedAt', timestamptz '2026-12-09T10:00:00Z',
    'card', jsonb_build_object('id', key, 'name', 'Card ' || key)))))
$$;
create function pg_temp.kept(k text) returns jsonb language sql as $$
  select c from jsonb_array_elements(public.my_wishlist_cards()->'cards') c where c->>'key' = k
$$;

select set_config('request.jwt.claims', '{"sub": "97999999-9999-9999-9999-999999999991", "role": "authenticated"}', true);
set local role authenticated;
select public.claim_username('wish_owner');
insert into checks values ('a card saves', pg_temp.push('a', true) = 'saved');
insert into checks values ('and comes back whole', (pg_temp.kept('a')->>'wanted')::boolean
  and pg_temp.kept('a')->'card'->>'name' = 'Card a'
  and (pg_temp.kept('a')->>'addedAt')::timestamptz = '2026-12-09T10:00:00Z');
select pg_temp.push('a', false);
insert into checks values ('taking it off is kept for other devices',
  not (pg_temp.kept('a')->>'wanted')::boolean and pg_temp.kept('a')->'card' = 'null'::jsonb);
select pg_temp.push('a', true);
insert into checks values ('adding it again works', (pg_temp.kept('a')->>'wanted')::boolean);
insert into checks values ('an empty upload is fine', public.sync_wishlist_cards('{"cards": []}'::jsonb) = 'saved');
insert into checks values ('too much at once stops', (select public.sync_wishlist_cards(jsonb_build_object('cards',
  jsonb_agg(jsonb_build_object('key', 'n' || n, 'card', '{}'::jsonb, 'wanted', true, 'addedAt', now()))))
  from generate_series(1, 2001) n) = 'full');
insert into checks values ('later pulls are only what changed',
  jsonb_array_length(public.my_wishlist_cards(now() + interval '1 hour')->'cards') = 0);
do $$ begin
  perform * from public.wishlist_cards;
  insert into checks values ('the table is closed to its owner''s API calls', false);
exception when insufficient_privilege then null; end $$;

-- Nobody else.
select set_config('request.jwt.claims', '{"sub": "97999999-9999-9999-9999-999999999992", "role": "authenticated"}', true);
select public.claim_username('wish_other');
insert into checks values ('others see nothing', public.my_wishlist_cards()->'cards' = '[]'::jsonb);
select pg_temp.push('a', false);
reset role;
select set_config('request.jwt.claims', '', true);
set local role anon;
do $$ begin
  perform public.my_wishlist_cards();
  insert into checks values ('signed out can''t read', false);
exception when insufficient_privilege then null; end $$;
do $$ begin
  perform public.sync_wishlist_cards('{"cards": []}'::jsonb);
  insert into checks values ('signed out can''t write', false);
exception when insufficient_privilege then null; end $$;
reset role;

select set_config('request.jwt.claims', '{"sub": "97999999-9999-9999-9999-999999999991", "role": "authenticated"}', true);
set local role authenticated;
insert into checks values ('others can''t change mine', (pg_temp.kept('a')->>'wanted')::boolean);
reset role;

delete from auth.users where id = '97999999-9999-9999-9999-999999999991';
insert into checks values ('deleting the account deletes the list', not exists (select 1 from public.wishlist_cards
  where owner_id = '97999999-9999-9999-9999-999999999991'));
do $$ declare failed text; begin
  select string_agg(name, ', ') into failed from checks where not coalesce(ok, false);
  if failed is not null then raise exception 'failed: %', failed; end if;
end $$;
rollback;
