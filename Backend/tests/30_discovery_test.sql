-- Publishing and discovery tests (PRD Phase 4 acceptance: searching "Entei"
-- returns ranked public pages containing Entei; private, blocked and removed
-- pages never appear).
\set ON_ERROR_STOP 1
begin;

insert into auth.users (id) values
  ('11111111-1111-1111-1111-111111111111'),  -- ash: creator
  ('22222222-2222-2222-2222-222222222222'),  -- misty: creator
  ('33333333-3333-3333-3333-333333333333');  -- brock: viewer
update public.profiles set username = 'ash' where id = '11111111-1111-1111-1111-111111111111';
update public.profiles set username = 'misty' where id = '22222222-2222-2222-2222-222222222222';

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

create function pg_temp.as_user(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;

-- Helper: a page with the given card names (owned flags) for a user. Discover
-- only shows full pages (20261228000000_discover_tabs), so unless `fill` is
-- false the other pockets get owned "Filler" cards in the same language.
create function pg_temp.make_page(owner text, page_id text, title text, names text[], owned boolean[], lang text default 'en', fill boolean default true)
returns void language plpgsql as $$
declare i integer;
begin
  insert into public.binders (id, owner_id, title)
  values (('aaaaaaaa-0000-0000-0000-' || right(page_id, 12))::uuid, owner::uuid, 'B')
  on conflict do nothing;
  insert into public.pages (id, binder_id, owner_id, title, layout, tags)
  values (page_id::uuid, ('aaaaaaaa-0000-0000-0000-' || right(page_id, 12))::uuid, owner::uuid, title, 'pocket9', '{beasts}');
  for i in 1..9 loop
    insert into public.slots (page_id, position, card_snapshot, state)
    values (page_id::uuid, i - 1,
      case when i <= cardinality(names) then jsonb_build_object('id', 'c' || i, 'name', names[i], 'setName', 'S', 'number', i::text, 'language', lang)
           when fill and cardinality(names) > 0 then jsonb_build_object('id', 'f' || i, 'name', 'Filler', 'setName', 'S', 'number', i::text, 'language', lang) end,
      case when i > cardinality(names) and not (fill and cardinality(names) > 0) then 'empty'
           when i > cardinality(names) or owned[i] then 'owned' else 'wanted' end);
  end loop;
end $$;

select pg_temp.make_page('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000001', 'Legendary beasts', array['Entei', 'Raikou', 'Suicune'], array[true, true, false]);
select pg_temp.make_page('22222222-2222-2222-2222-222222222222', 'bbbbbbbb-0000-0000-0000-000000000002', 'Fire types', array['Entei V', 'Charizard'], array[true, true]);
select pg_temp.make_page('22222222-2222-2222-2222-222222222222', 'bbbbbbbb-0000-0000-0000-000000000003', 'Private Entei', array['Entei'], array[true]);
select pg_temp.make_page('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000004', 'Removed Entei', array['Entei'], array[false]);
select pg_temp.make_page('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000005', 'Empty page', array[]::text[], array[]::boolean[]);
select pg_temp.make_page('22222222-2222-2222-2222-222222222222', 'bbbbbbbb-0000-0000-0000-000000000006', 'Pikachu JP', array['Pikachu'], array[false], 'ja');
select pg_temp.make_page('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000008', 'Half Entei', array['Entei', 'Raikou'], array[true, true], fill => false);

-- Publishing rules ---------------------------------------------------------------
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
select public.publish_page('bbbbbbbb-0000-0000-0000-000000000001');
select public.publish_page('bbbbbbbb-0000-0000-0000-000000000004');
select public.publish_page('bbbbbbbb-0000-0000-0000-000000000008');
do $$ begin
  begin perform public.publish_page('bbbbbbbb-0000-0000-0000-000000000005'); raise exception 'published empty page';
  exception when sqlstate 'P0001' then if sqlerrm <> 'Add at least one card before publishing.' then raise; end if; end;
  begin perform public.publish_page('bbbbbbbb-0000-0000-0000-000000000002'); raise exception 'published someone else''s page';
  exception when sqlstate 'P0001' then if sqlerrm <> 'Page not found.' then raise; end if; end;
end $$;
insert into checks values ('publish rules enforced', true);
reset role;

select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
select public.publish_page('bbbbbbbb-0000-0000-0000-000000000002');
select public.publish_page('bbbbbbbb-0000-0000-0000-000000000006');
reset role;

-- No username, no publishing.
insert into auth.users (id) values ('44444444-4444-4444-4444-444444444444');
select pg_temp.make_page('44444444-4444-4444-4444-444444444444', 'bbbbbbbb-0000-0000-0000-000000000007', 'Nameless', array['Entei'], array[true]);
select pg_temp.as_user('44444444-4444-4444-4444-444444444444');
set local role authenticated;
do $$ begin
  perform public.publish_page('bbbbbbbb-0000-0000-0000-000000000007'); raise exception 'published without username';
exception when sqlstate 'P0001' then if sqlerrm <> 'Choose a username before publishing.' then raise; end if;
end $$;
reset role;
insert into checks values ('username required to publish', true);

-- Counts and moderation (service role sets them; clients can't).
update public.pages set save_count = 10, like_count = 2 where id = 'bbbbbbbb-0000-0000-0000-000000000002';
update public.pages set save_count = 3, like_count = 50 where id = 'bbbbbbbb-0000-0000-0000-000000000001';
update public.pages set moderation_status = 'removed' where id = 'bbbbbbbb-0000-0000-0000-000000000004';

-- Search by card -----------------------------------------------------------------
select pg_temp.as_user('33333333-3333-3333-3333-333333333333');
set local role authenticated;
insert into checks values ('entei finds public pages, saves first',
  (select array_agg(title order by ord) from (select title, row_number() over () ord from public.pages_with_card(species => 'Entei')) x)
  = array['Fire types', 'Legendary beasts']);
insert into checks values ('private and removed pages never appear',
  not exists (select 1 from public.pages_with_card(species => 'entei') where title in ('Private Entei', 'Removed Entei')));
insert into checks values ('likes sort',
  (select title from public.pages_with_card(species => 'entei', sort => 'likes') limit 1) = 'Legendary beasts');
insert into checks values ('species matches whole words only',
  not exists (select 1 from public.pages_with_card(species => 'ente')));
insert into checks values ('complete filter',
  (select array_agg(title) from public.pages_with_card(species => 'entei', complete => true)) = array['Fire types']);
insert into checks values ('language filter',
  not exists (select 1 from public.pages_with_card(species => 'pikachu', lang => 'en'))
  and exists (select 1 from public.pages_with_card(species => 'pikachu', lang => 'ja')));
insert into checks values ('matching card count and completion',
  (select (matching_cards, filled, owned) = (1, 9, 8) from public.pages_with_card(species => 'entei') where title = 'Legendary beasts'));
insert into checks values ('needs a card or species', not exists (select 1 from public.pages_with_card()));
insert into checks values ('grid included', (select jsonb_array_length(grid->'slots') from public.pages_with_card(species => 'entei') limit 1) = 9);


-- Discover shows full pages only: a public page with empty pockets stays out
-- of card search, the feed, Top and New, but its creator's profile has it.
insert into checks values ('not-full page left out of search',
  not exists (select 1 from public.pages_with_card(species => 'raikou') where title = 'Half Entei')
  and exists (select 1 from public.pages_with_card(species => 'raikou') where title = 'Legendary beasts'));
insert into checks values ('not-full page left out of feed',
  not exists (select 1 from public.shuffle_feed(page_size => 30) where title = 'Half Entei'));
insert into checks values ('page_is_full', public.page_is_full(9, 9) and not public.page_is_full(8, 9) and not public.page_is_full(0, 0));
insert into checks values ('new pages: full pages, newest first',
  (select array_agg(title order by ord) from (select title, row_number() over () ord from public.new_pages()) x)
  = (select array_agg(title order by published_at desc, id) from public.public_page_cards
     where title in ('Legendary beasts', 'Fire types', 'Pikachu JP')));

-- Blocking hides a creator everywhere.
insert into public.blocks (blocker_id, blocked_id) values (auth.uid(), '22222222-2222-2222-2222-222222222222');
insert into checks values ('blocked creator hidden from search',
  (select array_agg(title) from public.pages_with_card(species => 'entei')) = array['Legendary beasts']);
insert into checks values ('blocked creator hidden from feed',
  not exists (select 1 from public.shuffle_feed() where creator_username = 'misty'));
insert into checks values ('blocked creator profile hidden', public.creator_profile('misty') is null);
delete from public.blocks where blocker_id = auth.uid();

-- Feed -------------------------------------------------------------------------
insert into checks values ('feed returns public pages', (select count(*) from public.shuffle_feed()) = 3);
insert into checks values ('feed skips seen pages',
  (select count(*) from public.shuffle_feed(array['bbbbbbbb-0000-0000-0000-000000000001'::uuid])) = 2);
insert into checks values ('feed personalizes by interest',
  (select bucket from public.shuffle_feed(interests => array['Pikachu']) where title = 'Pikachu JP') = 'personalized');
insert into checks values ('feed spreads creators',
  (select array_agg(creator_username order by ord) from (select creator_username, row_number() over () ord from public.shuffle_feed()) x)
    in (array['misty', 'ash', 'misty'], array['ash', 'misty', 'misty']));
reset role;

-- Never blank: when everything is seen, seed pages come back.
update public.pages set is_seed = true where id = 'bbbbbbbb-0000-0000-0000-000000000001';
select pg_temp.as_user('33333333-3333-3333-3333-333333333333');
set local role authenticated;
insert into checks values ('feed falls back to seeds',
  (select array_agg(bucket) from public.shuffle_feed(array[
    'bbbbbbbb-0000-0000-0000-000000000001', 'bbbbbbbb-0000-0000-0000-000000000002',
    'bbbbbbbb-0000-0000-0000-000000000006']::uuid[])) = array['seed']);

-- Creator profile
insert into checks values ('not-full page still on its creator''s profile',
  exists (select 1 from public.creator_pages('11111111-1111-1111-1111-111111111111') where title = 'Half Entei'));
insert into checks values ('creator profile totals',
  (select (public.creator_profile('Misty')->>'savesReceived')::int) = 10
  and (select (public.creator_profile('misty')->>'pageCount')::int) = 2);
insert into checks values ('creator pages', (select count(*) from public.creator_pages('22222222-2222-2222-2222-222222222222')) = 2);
reset role;

-- Anonymous visitors can browse public pages.
set local role anon;
insert into checks values ('anon can search pages', exists (select 1 from public.pages_with_card(species => 'entei')));
insert into checks values ('anon can browse feed', exists (select 1 from public.shuffle_feed()));
reset role;

-- Unpublish removes the page from discovery.
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
select public.unpublish_page('bbbbbbbb-0000-0000-0000-000000000001');
reset role;
select pg_temp.as_user('33333333-3333-3333-3333-333333333333');
set local role authenticated;
insert into checks values ('unpublished page gone',
  not exists (select 1 from public.pages_with_card(species => 'entei') where title = 'Legendary beasts'));
reset role;

-- Top leaves out pages that aren't full, even with the most likes.
insert into public.page_likes (user_id, page_id) values
  ('33333333-3333-3333-3333-333333333333', 'bbbbbbbb-0000-0000-0000-000000000008'),
  ('22222222-2222-2222-2222-222222222222', 'bbbbbbbb-0000-0000-0000-000000000008'),
  ('33333333-3333-3333-3333-333333333333', 'bbbbbbbb-0000-0000-0000-000000000002');
insert into checks values ('top: full pages only',
  (select array_agg(title) from public.top_pages('week')) = array['Fire types']);

-- EN / JP: one card in a language is enough, so a mixed page matches both.
select pg_temp.make_page('22222222-2222-2222-2222-222222222222', 'bbbbbbbb-0000-0000-0000-000000000009', 'Mixed', array['Snorlax', 'Munchlax'], array[true, true]);
update public.slots set card_snapshot = card_snapshot || '{"language": "ja"}'
where page_id = 'bbbbbbbb-0000-0000-0000-000000000009' and position = 0;
update public.pages set visibility = 'public', published_at = now() where id = 'bbbbbbbb-0000-0000-0000-000000000009';
insert into checks values ('mixed page shows under EN and JP',
  exists (select 1 from public.pages_with_card(species => 'snorlax', lang => 'en'))
  and exists (select 1 from public.pages_with_card(species => 'snorlax', lang => 'ja'))
  and (select languages from public.pages_with_card(species => 'snorlax')) = array['en', 'ja']);
insert into checks values ('one-language page stays out of the other filter',
  not exists (select 1 from public.pages_with_card(species => 'entei', lang => 'ja'))
  and exists (select 1 from public.pages_with_card(species => 'entei', lang => 'en')));

-- Ranking: saves outweigh likes, all else equal (PRD: Ranking rule).
insert into checks values ('saves outrank likes',
  public.page_score(10, 0, now(), 9, 9, true, 0) > public.page_score(0, 50, now(), 9, 9, true, 0));
insert into checks values ('recency helps but does not beat saves',
  public.page_score(0, 0, now(), 9, 9, true, 0) > public.page_score(0, 0, now() - interval '60 days', 9, 9, true, 0)
  and public.page_score(20, 0, now() - interval '60 days', 9, 9, true, 0) > public.page_score(0, 0, now(), 9, 9, true, 0));
insert into checks values ('reports penalize', public.page_score(5, 5, now(), 9, 9, true, 3) < public.page_score(5, 5, now(), 9, 9, true, 0));

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
