-- Popular ranks by likes, saves and copies, and This week gets MyBinder picks
-- to fill a quiet week (Chris, 2026-12-23).
--
-- * page_popularity(): 3 points per person who saved or copied a page and 1
--   per like. Points halve every 30 days, so older ones slowly count less.
--   Saving and copying the same page is one save, as everywhere else. The
--   page's own creator never counts (the like and save functions already
--   refuse it; this also covers rows written any other way).
-- * shuffle_feed (Popular): same arguments and columns as in
--   20261228000000_discover_tabs.sql, now ordered by that score instead of the
--   40/40/20 trending, personal and new mix. "personalized" only labels a page
--   with the viewer's cards ("For you"); it no longer moves it up. Reports
--   still lower a page, by as much as page_score takes off.
-- * discover_picks: MyBinder starter pages (is_seed), in an order that changes
--   every week. The app adds them after This week's ranked pages. top_pages
--   itself still never contains a starter page.
-- * Full pages only and no master set pages, as before.
--
-- Functions only: no table or row changes. To undo: re-run shuffle_feed from
-- 20261228000000_discover_tabs.sql, then
-- drop function public.discover_picks(integer), public.page_popularity();

create or replace function public.page_popularity()
returns table (page_id uuid, points double precision)
language sql
stable
-- Definer: likes and saves are private to each user under RLS. Not callable
-- by clients; shuffle_feed uses it.
security definer
set search_path = ''
as $$
  select e.page_id,
         sum(e.weight * power(0.5::double precision,
             greatest(extract(epoch from (now() - e.created_at)) / 86400.0, 0)::double precision / 30))
  from (
    select s.page_id, s.user_id, s.created_at, 3::double precision as weight from public.page_savers s
    union all
    select l.page_id, l.user_id, l.created_at, 1::double precision from public.page_likes l
  ) e
  join public.pages p on p.id = e.page_id
  where e.user_id <> p.owner_id
  group by e.page_id
$$;
revoke all on function public.page_popularity() from public, anon, authenticated;

create or replace function public.shuffle_feed(
  seen uuid[] default '{}',
  interests text[] default '{}',
  page_size integer default 10
)
returns table (
  id uuid, creator_id uuid, creator_username text, title text, tags text[], layout text,
  published_at timestamptz, save_count integer, like_count integer, is_seed boolean,
  source_creator_username text, filled integer, owned integer, languages text[], capacity integer,
  grid jsonb, score double precision, bucket text
)
language plpgsql
stable
-- Definer: reads page_popularity. Blocks are applied here, not by RLS.
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  wanted integer := least(greatest(page_size, 1), 30);
  interest_names text[];
begin
  -- The viewer's own cards (owned or wanted) plus any species they asked for.
  select coalesce(array_agg(distinct x), '{}') into interest_names from (
    select public.normalize_search_text(sl.card_snapshot->>'name') as x
    from public.slots sl join public.pages p on p.id = sl.page_id
    where me is not null and p.owner_id = me and sl.card_snapshot is not null
    union
    select public.normalize_search_text(i) from unnest(interests) i
  ) names where x <> '';

  return query
  with popular as (
    select c.*, coalesce(pop.points, 0) - 2 * ln(1 + greatest(p.report_count, 0)) as points
    from public.public_page_cards c
    join public.pages p on p.id = c.id
    left join public.page_popularity() pop on pop.page_id = c.id
    where not (c.id = any(seen)) and (me is null or c.creator_id <> me)
      and not p.is_set_page
      and public.page_is_full(c.filled, c.capacity)
      and not exists (select 1 from public.blocks b where b.blocker_id = me and b.blocked_id = c.creator_id)
    order by points desc, c.published_at desc nulls last, c.id
    limit wanted
  )
  select o.id, o.creator_id, o.creator_username, o.title, o.tags, o.layout, o.published_at,
         o.save_count, o.like_count, o.is_seed, o.source_creator_username, o.filled, o.owned,
         o.languages, o.capacity, o.grid, o.points,
         case when exists (
           select 1 from jsonb_array_elements(o.grid->'slots') s
           where jsonb_typeof(s->'card') = 'object'
             and public.normalize_search_text(s->'card'->>'name') = any(interest_names)
         ) then 'personalized' else 'trending' end
  from popular o
  order by o.points desc, o.published_at desc nulls last, o.id;

  -- Never blank: if nothing new is left, start over with starter pages.
  if not found then
    return query
    select c.id, c.creator_id, c.creator_username, c.title, c.tags, c.layout, c.published_at,
           c.save_count, c.like_count, c.is_seed, c.source_creator_username, c.filled, c.owned,
           c.languages, c.capacity, c.grid, c.score, 'seed'::text
    from public.public_page_cards c
    where c.is_seed and public.page_is_full(c.filled, c.capacity)
      and not exists (select 1 from public.blocks b where b.blocker_id = me and b.blocked_id = c.creator_id)
    order by random()
    limit wanted;
  end if;
end;
$$;
revoke all on function public.shuffle_feed(uuid[], text[], integer) from public;
grant execute on function public.shuffle_feed(uuid[], text[], integer) to anon, authenticated;

create or replace function public.discover_picks(page_size integer default 10)
returns table (
  id uuid, creator_id uuid, creator_username text, title text, tags text[], layout text,
  published_at timestamptz, save_count integer, like_count integer, is_seed boolean,
  source_creator_username text, filled integer, owned integer, languages text[], capacity integer,
  grid jsonb, score double precision
)
language sql
stable
security invoker
set search_path = ''
as $$
  select c.id, c.creator_id, c.creator_username, c.title, c.tags, c.layout, c.published_at,
         c.save_count, c.like_count, c.is_seed, c.source_creator_username, c.filled, c.owned,
         c.languages, c.capacity, c.grid, c.score
  from public.public_page_cards c
  where c.is_seed and public.page_is_full(c.filled, c.capacity)
  order by md5(c.id::text || to_char(now() at time zone 'utc', 'IYYY-IW')), c.id
  limit least(greatest(page_size, 1), 50)
$$;
revoke all on function public.discover_picks(integer) from public;
grant execute on function public.discover_picks(integer) to anon, authenticated;
