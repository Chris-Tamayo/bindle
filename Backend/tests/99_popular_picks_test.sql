-- Popular (likes, saves and copies, fading with age) and MyBinder picks.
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
select pg_temp.make(1, 1, 'Old hit');       -- 3 saves, 90 days ago: 9 / 8 points
select pg_temp.make(2, 1, 'Fresh save');    -- 1 save now: 3
select pg_temp.make(3, 1, 'Two likes');     -- 2 likes now: 2
select pg_temp.make(4, 1, 'Own likes');     -- 5 rows by its own creator and nobody else: 0
select pg_temp.make(5, 1, 'Not full', 3);
select pg_temp.make(6, 1, 'Set page', 4, false, true);
select pg_temp.make(7, 10, 'Pick A', 4, true);
select pg_temp.make(8, 10, 'Pick B', 4, true);
select pg_temp.make(9, 10, 'Pick not full', 2, true);
select pg_temp.make(10, 1, 'Copied');       -- saved and copied by one person: 3, not 6

insert into public.page_bookmarks (user_id, page_id, created_at)
select pg_temp.u(i), pg_temp.p(1), now() - interval '90 days' from generate_series(2, 4) i;
insert into public.page_bookmarks (user_id, page_id, created_at) values
  (pg_temp.u(2), pg_temp.p(2), now()), (pg_temp.u(1), pg_temp.p(4), now()), (pg_temp.u(2), pg_temp.p(10), now() - interval '1 day');
insert into public.page_saves (user_id, source_page_id, created_at) values (pg_temp.u(2), pg_temp.p(10), now());
insert into public.page_likes (user_id, page_id) values
  (pg_temp.u(2), pg_temp.p(3)), (pg_temp.u(3), pg_temp.p(3)), (pg_temp.u(1), pg_temp.p(4)),
  (pg_temp.u(2), pg_temp.p(5)), (pg_temp.u(2), pg_temp.p(6)), (pg_temp.u(4), pg_temp.p(8));

insert into checks values ('points fade by half every 30 days',
  (select round(points::numeric, 3) from public.page_popularity() where page_id = pg_temp.p(1)) = 1.125);
insert into checks values ('own likes and saves never count',
  not exists (select 1 from public.page_popularity() where page_id = pg_temp.p(4)));
insert into checks values ('saving and copying is one save',
  (select points > 2.9 and points <= 3 from public.page_popularity() where page_id = pg_temp.p(10)));

select pg_temp.as_user(pg_temp.u(9)::text);
set local role authenticated;
insert into checks values ('popular order',
  (select array_agg(title order by ord) from (select title, row_number() over () ord from public.shuffle_feed(page_size => 30)) x)
  = array['Fresh save', 'Copied', 'Two likes', 'Old hit', 'Pick B', 'Pick A', 'Own likes']);
insert into checks values ('cards you like label a page but don''t move it',
  (select array_agg(title || ':' || bucket order by ord) from (select title, bucket, row_number() over () ord from public.shuffle_feed(interests => array['Two likes'], page_size => 3)) x)
  = array['Fresh save:trending', 'Copied:trending', 'Two likes:personalized']);
insert into checks values ('paging by seen continues the order',
  (select title from public.shuffle_feed(array[pg_temp.p(2), pg_temp.p(10)], page_size => 1)) = 'Two likes');
insert into checks values ('picks: full starter pages only',
  (select array_agg(title order by title) from public.discover_picks()) = array['Pick A', 'Pick B']);
insert into checks values ('picks stay out of top pages',
  not exists (select 1 from public.top_pages('week') where is_seed) and not exists (select 1 from public.top_pages('all') where is_seed));
reset role;
update public.pages set report_count = 1 where id = pg_temp.p(10);
set local role authenticated;
insert into checks values ('a report lowers a page',
  (select title from public.shuffle_feed(array[pg_temp.p(2)], page_size => 1)) = 'Two likes');
insert into public.blocks (blocker_id, blocked_id) values (auth.uid(), pg_temp.u(1));
insert into checks values ('blocked creators stay out of popular',
  not exists (select 1 from public.shuffle_feed() where creator_id = pg_temp.u(1)));
do $$ begin
  perform * from public.page_popularity(); insert into checks values ('popularity is not callable by clients', false);
exception when insufficient_privilege then insert into checks values ('popularity is not callable by clients', true);
end $$;
reset role;

select pg_temp.as_user(pg_temp.u(1)::text);
set local role authenticated;
insert into checks values ('your own pages are not in your popular feed',
  not exists (select 1 from public.shuffle_feed(page_size => 30) where creator_id = auth.uid()));
reset role;
select set_config('request.jwt.claims', '', true);
set local role anon;
insert into checks values ('signed out can read both',
  exists (select 1 from public.shuffle_feed()) and exists (select 1 from public.discover_picks()));
reset role;

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
