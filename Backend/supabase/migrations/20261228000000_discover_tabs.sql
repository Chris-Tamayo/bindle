-- Discover option A (owner, 2026-12-15): tabs Popular / This week / New,
-- and a page shows anywhere on Discover only when every pocket is filled
-- ("it should only show up in discover if every pocket is filled").
--
-- * page_is_full(filled, capacity): the one rule, used by every Discover list.
-- * shuffle_feed (Popular), top_pages (This week, Top pages) and
--   pages_with_card (card search, "On public pages") are redefined from their
--   latest versions with only that filter added.
-- * new_pages (New): full public pages, newest first. Seed pages are left
--   out, as in Top, so New is real people's pages.
-- * Profiles and share links still show every public page; they aren't Discover.

create or replace function public.page_is_full(filled integer, capacity integer)
returns boolean
language sql
immutable
parallel safe
set search_path = ''
as $$
  select capacity > 0 and coalesce(filled, 0) >= capacity
$$;

grant execute on function public.page_is_full(integer, integer) to anon, authenticated;

-- Card search: as in 20261211000000_publishing_and_discovery.sql, full pages only.
create or replace function public.pages_with_card(
  card uuid default null,
  species text default null,
  sort text default 'saves',
  lang text default null,
  layout_filter text default null,
  complete boolean default null,
  page_size integer default 20,
  page_offset integer default 0
)
returns table (
  id uuid, creator_id uuid, creator_username text, title text, tags text[], layout text,
  published_at timestamptz, save_count integer, like_count integer, is_seed boolean,
  source_creator_username text, filled integer, owned integer, languages text[], capacity integer,
  grid jsonb, score double precision, matching_cards integer
)
language sql
stable
security invoker
set search_path = ''
as $$
  with needle as (select public.normalize_search_text(species) as q)
  select c.id, c.creator_id, c.creator_username, c.title, c.tags, c.layout, c.published_at,
         c.save_count, c.like_count, c.is_seed, c.source_creator_username, c.filled, c.owned,
         c.languages, c.capacity, c.grid, c.score, m.matching
  from public.public_page_cards c
  cross join needle
  cross join lateral (
    select count(*)::integer as matching
    from public.slots sl
    where sl.page_id = c.id and sl.state <> 'empty'
      and (
        (card is not null and sl.card_id = card)
        or (card is null and needle.q <> '' and
            (' ' || public.normalize_search_text(sl.card_snapshot->>'name') || ' ') like '% ' || needle.q || ' %')
      )
  ) m
  where (card is not null or coalesce(needle.q, '') <> '')
    and public.page_is_full(c.filled, c.capacity)
    and m.matching > 0
    and (lang is null or c.languages = array[lang])
    and (layout_filter is null or c.layout = layout_filter)
    and (complete is null or (c.filled > 0 and c.owned = c.filled) = complete)
  order by
    case when sort = 'saves' then c.save_count end desc nulls last,
    case when sort = 'saves' then c.like_count end desc nulls last,
    case when sort = 'likes' then c.like_count end desc nulls last,
    case when sort = 'newest' then c.published_at end desc nulls last,
    c.score desc, c.published_at desc
  limit least(greatest(page_size, 1), 50)
  offset greatest(page_offset, 0)
$$;

grant execute on function public.pages_with_card(uuid, text, text, text, text, boolean, integer, integer) to anon, authenticated;

-- Popular: as in 20261211000000_publishing_and_discovery.sql, full pages only.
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
security invoker
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  wanted integer := least(greatest(page_size, 1), 30);
  n_trending integer := ceil(wanted * 0.4);
  n_personal integer := ceil(wanted * 0.4);
  n_new integer;
  interest_names text[];
begin
  n_new := greatest(wanted - n_trending - n_personal, 1);

  -- The viewer's own cards (owned or wanted) plus any species they asked for.
  select coalesce(array_agg(distinct x), '{}') into interest_names from (
    select public.normalize_search_text(sl.card_snapshot->>'name') as x
    from public.slots sl join public.pages p on p.id = sl.page_id
    where me is not null and p.owner_id = me and sl.card_snapshot is not null
    union
    select public.normalize_search_text(i) from unnest(interests) i
  ) names where x <> '';

  return query
  with candidates as (
    select c.* from public.public_page_cards c
    where not (c.id = any(seen)) and (me is null or c.creator_id <> me)
      and public.page_is_full(c.filled, c.capacity)
  ),
  trending as (
    select c.*, 'trending'::text as bucket,
           row_number() over (order by c.score desc, c.published_at desc) as rn
    from candidates c
  ),
  personal as (
    select c.*, 'personalized'::text as bucket,
           row_number() over (order by c.score desc) as rn
    from candidates c
    where exists (
      select 1 from jsonb_array_elements(c.grid->'slots') s
      where s->'card' is not null and jsonb_typeof(s->'card') = 'object'
        and public.normalize_search_text(s->'card'->>'name') = any(interest_names)
    )
  ),
  fresh as (
    select c.*, 'new'::text as bucket,
           row_number() over (order by c.published_at desc) as rn
    from candidates c
    where c.published_at > now() - interval '14 days' and c.save_count < 5
  ),
  picked as (
    select distinct on (u.id) u.*
    from (
      select * from personal where rn <= n_personal
      union all select * from fresh where rn <= n_new
      union all select * from trending where rn <= wanted
    ) u
    order by u.id, case u.bucket when 'personalized' then 0 when 'new' then 1 else 2 end
  ),
  ordered as (
    select p.*,
           -- Spread creators: each creator's pages get positions 1, 2, ... and
           -- the feed takes every creator's first page before anyone's second.
           row_number() over (partition by p.creator_id order by p.score desc) as creator_rank,
           row_number() over (partition by p.bucket order by p.score desc) as bucket_rank
    from picked p
  )
  select o.id, o.creator_id, o.creator_username, o.title, o.tags, o.layout, o.published_at,
         o.save_count, o.like_count, o.is_seed, o.source_creator_username, o.filled, o.owned,
         o.languages, o.capacity, o.grid, o.score, o.bucket
  from ordered o
  order by o.creator_rank, o.bucket_rank, case o.bucket when 'trending' then 0 when 'personalized' then 1 else 2 end
  limit wanted;

  -- Never blank: if nothing new is left, start over with seed pages.
  if not found then
    return query
    select c.id, c.creator_id, c.creator_username, c.title, c.tags, c.layout, c.published_at,
           c.save_count, c.like_count, c.is_seed, c.source_creator_username, c.filled, c.owned,
           c.languages, c.capacity, c.grid, c.score, 'seed'::text
    from public.public_page_cards c
    where c.is_seed and public.page_is_full(c.filled, c.capacity)
    order by random()
    limit wanted;
  end if;
end;
$$;

grant execute on function public.shuffle_feed(uuid[], text[], integer) to anon, authenticated;

-- This week and Top pages: as in 20261227000000_saved_pages_and_binders.sql
-- (saves from page_savers), full pages only.
create or replace function public.top_pages(
  period text default 'week',
  page_size integer default 20,
  page_offset integer default 0
)
returns table (
  id uuid, creator_id uuid, creator_username text, title text, tags text[], layout text,
  published_at timestamptz, save_count integer, like_count integer, is_seed boolean,
  source_creator_username text, filled integer, owned integer, languages text[], capacity integer,
  grid jsonb, score double precision, period_saves integer, period_likes integer
)
language sql
stable
-- Definer: page_saves and page_likes are private to each user under RLS, and
-- only their counts leave this function.
security definer
set search_path = ''
as $$
  with bounds as (
    select case period
             when 'week' then now() - interval '7 days'
             when 'month' then now() - interval '30 days'
             else '-infinity'::timestamptz
           end as starts
  ), saves as (
    select s.page_id, count(*)::integer as n
    from public.page_savers s, bounds
    where s.created_at >= bounds.starts
    group by s.page_id
  ), likes as (
    select l.page_id, count(*)::integer as n
    from public.page_likes l, bounds
    where l.created_at >= bounds.starts
    group by l.page_id
  )
  select c.id, c.creator_id, c.creator_username, c.title, c.tags, c.layout, c.published_at,
         c.save_count, c.like_count, c.is_seed, c.source_creator_username, c.filled, c.owned,
         c.languages, c.capacity, c.grid, c.score,
         coalesce(s.n, 0) as period_saves, coalesce(l.n, 0) as period_likes
  from public.public_page_cards c
  left join saves s on s.page_id = c.id
  left join likes l on l.page_id = c.id
  where period in ('week', 'month', 'all')
    and not c.is_seed
    and public.page_is_full(c.filled, c.capacity)
    and (s.n is not null or l.n is not null)
    and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = c.creator_id)
  order by coalesce(s.n, 0) desc, coalesce(l.n, 0) desc, c.published_at desc, c.id
  limit least(greatest(page_size, 1), 50)
  offset greatest(page_offset, 0)
$$;

revoke all on function public.top_pages(text, integer, integer) from public;
grant execute on function public.top_pages(text, integer, integer) to anon, authenticated;

-- New: full public pages, newest first.
create or replace function public.new_pages(
  page_size integer default 20,
  page_offset integer default 0
)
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
  where not c.is_seed
    and public.page_is_full(c.filled, c.capacity)
    and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = c.creator_id)
  order by c.published_at desc nulls last, c.id
  limit least(greatest(page_size, 1), 50)
  offset greatest(page_offset, 0)
$$;

grant execute on function public.new_pages(integer, integer) to anon, authenticated;
