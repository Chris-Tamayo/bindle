-- Discover's list: browse, search, filters and sorts.
\set ON_ERROR_STOP 1
begin;
create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;
create function pg_temp.as_user(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;

-- u1 creates, u2..u9 react, u10 is @mybinder.
insert into auth.users (id) select ('00000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid from generate_series(1, 10) i;
update public.profiles set username = 'user' || right(id::text, 2) where id::text like '00000000-0000-0000-0000-0000000000%';
create function pg_temp.u(i integer) returns uuid language sql as $$
  select ('00000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid $$;
create function pg_temp.p(i integer) returns uuid language sql as $$
  select ('cccccccc-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid $$;

create function pg_temp.make(i integer, owner integer, t text, cards integer default 4, seed boolean default false, set_page boolean default false)
returns void language plpgsql as $$
begin
  insert into public.pages (id, owner_id, title, layout, is_seed, is_set_page, visibility, published_at)
  values (pg_temp.p(i), pg_temp.u(owner), t, 'pocket4', seed, set_page, 'public', now() - make_interval(days => 100 - i));
  insert into public.slots (page_id, position, card_snapshot, state)
  select pg_temp.p(i), n, case when n < cards then jsonb_build_object('id', t || n, 'name', t, 'setName', 'S', 'number', '1', 'language', 'en') end,
         case when n < cards then 'wanted' else 'empty' end
  from generate_series(0, 3) n;
end $$;
-- 1..4 by u1, 5 by u2, 7..8 starter pages by u10.
select pg_temp.make(1, 1, 'Entei');          -- 3 saves, 20 days ago
select pg_temp.make(2, 1, 'Entei V');        -- 1 save now
select pg_temp.make(3, 1, 'Enteis');         -- nothing
select pg_temp.make(4, 1, 'Not full', 3);
select pg_temp.make(5, 2, 'Lugia');          -- 1 like now
select pg_temp.make(6, 1, 'Set page', 4, false, true);
select pg_temp.make(7, 10, 'Entei ex', 4, true);  -- a starter page with a save
select pg_temp.make(8, 10, 'Mew', 4, true);
update public.slots set card_snapshot = card_snapshot || '{"language":"ja"}' where page_id = pg_temp.p(5) and position = 0;
update public.pages set layout = 'pocket9' where id = pg_temp.p(8);
insert into public.slots (page_id, position, card_snapshot, state)
select pg_temp.p(8), n, jsonb_build_object('id', 'm' || n, 'name', 'Mew', 'setName', 'S', 'number', '1', 'language', 'en'), 'wanted'
from generate_series(4, 8) n;

insert into public.page_bookmarks (user_id, page_id, created_at)
select pg_temp.u(i), pg_temp.p(1), now() - interval '20 days' from generate_series(2, 4) i;
insert into public.page_bookmarks (user_id, page_id, created_at) values
  (pg_temp.u(3), pg_temp.p(2), now()), (pg_temp.u(3), pg_temp.p(7), now());
insert into public.page_likes (user_id, page_id) values (pg_temp.u(3), pg_temp.p(5));

create function pg_temp.titles(sort text, species text default null, lang text default null, layout text default null,
                               size integer default 20, skip integer default 0)
returns text[] language sql as $$
  select array_agg(title order by ord) from (
    select title, row_number() over () ord
    from public.browse_pages(sort, species, lang, layout, '{}', size, skip)) x $$;

select pg_temp.as_user(pg_temp.u(9)::text);
set local role authenticated;
insert into checks values ('popular is the same order as shuffle_feed', pg_temp.titles('popular') =
  (select array_agg(title order by ord) from (select title, row_number() over () ord from public.shuffle_feed(page_size => 30)) x));
insert into checks values ('no set pages or pages with empty pockets',
  not pg_temp.titles('popular') && array['Not full', 'Set page'] and cardinality(pg_temp.titles('popular')) = 6);
insert into checks values ('week: ranked, then the rest', (pg_temp.titles('week'))[1:2] = array['Entei V', 'Lugia']
  and cardinality(pg_temp.titles('week')) = 6);
insert into checks values ('month', (pg_temp.titles('month'))[1:3] = array['Entei', 'Entei V', 'Lugia']);
insert into checks values ('all time', (pg_temp.titles('all'))[1:3] = array['Entei', 'Entei V', 'Lugia']);
insert into checks values ('starter pages are never ranked by saves',
  not exists (select 1 from public.browse_pages('all') where is_seed and period_saves is not null));
insert into checks values ('counts only for ranked pages', (select array_agg(title || period_saves || '/' || period_likes order by title)
  from public.browse_pages('week') where period_saves is not null) = array['Entei V1/0', 'Lugia0/1']);
insert into checks values ('newest, then starter pages',
  pg_temp.titles('newest') = array['Lugia', 'Enteis', 'Entei V', 'Entei', 'Mew', 'Entei ex']);
insert into checks values ('search matches whole words, with any sort',
  pg_temp.titles('newest', 'entei') = array['Entei V', 'Entei', 'Entei ex']
  and pg_temp.titles('week', ' ENTEI ') @> array['Entei V', 'Entei', 'Entei ex']);
insert into checks values ('language', pg_temp.titles('popular', null, 'ja') = array['Lugia']
  and cardinality(pg_temp.titles('popular', null, 'en')) = 6);
insert into checks values ('size', pg_temp.titles('popular', null, null, 'pocket9') = array['Mew']);
insert into checks values ('filters and search together', pg_temp.titles('popular', 'Mew', 'ja') is null);
insert into checks values ('paging continues the order',
  pg_temp.titles('month', size => 2) || pg_temp.titles('month', size => 4, skip => 2) = pg_temp.titles('month'));
insert into checks values ('interests label pages without moving them',
  (select array_agg(title order by title) from public.browse_pages(interests => array['Mew']) where bucket = 'personalized') = array['Mew']);
-- Card IDs here are the title plus the pocket: 'Entei0' is on page 'Entei'.
create function pg_temp.mine(sort text, ids text[], species text default null, size integer default 20, skip integer default 0)
returns text[] language sql as $$
  select array_agg(title order by ord) from (
    select title, row_number() over () ord
    from public.browse_pages(sort, species, page_size => size, page_offset => skip, owned_ids => ids)) x $$;
insert into checks values ('my cards: only pages with one, most owned first, ties in popular order',
  pg_temp.mine('owned', array['Entei0', 'Mew0', 'Mew1', 'Mew2', 'Lugia0', 'Lugia1', 'Lugia2', 'nothing'])
  = array['Lugia', 'Mew', 'Entei']);
insert into checks values ('my cards: any sort and search',
  pg_temp.mine('newest', array['Entei0', 'Mew0', 'Lugia0']) = array['Lugia', 'Entei', 'Mew']
  and pg_temp.mine('owned', array['Entei0', 'Mew0'], 'entei') = array['Entei']);
insert into checks values ('my cards: paging continues the order',
  pg_temp.mine('owned', array['Entei0', 'Mew0', 'Lugia0', 'Lugia1'], size => 1)
  || pg_temp.mine('owned', array['Entei0', 'Mew0', 'Lugia0', 'Lugia1'], size => 5, skip => 1)
  = pg_temp.mine('owned', array['Entei0', 'Mew0', 'Lugia0', 'Lugia1']));
insert into checks values ('my cards: none owned lists nothing', pg_temp.mine('owned', '{}') is null);
insert into public.blocks (blocker_id, blocked_id) values (auth.uid(), pg_temp.u(2));
insert into checks values ('blocked creators are left out', not pg_temp.titles('newest') @> array['Lugia']);
reset role;

select pg_temp.as_user(pg_temp.u(1)::text);
set local role authenticated;
insert into checks values ('your own pages: not in Popular, but in Newest and search',
  not pg_temp.titles('popular') && array['Entei', 'Entei V', 'Enteis']
  and pg_temp.titles('newest') @> array['Entei'] and pg_temp.titles('popular', 'Entei') @> array['Entei']);
reset role;
select set_config('request.jwt.claims', '', true);
set local role anon;
insert into checks values ('signed out can browse', cardinality(pg_temp.titles('popular')) = 6);
reset role;

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
