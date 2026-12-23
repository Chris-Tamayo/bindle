-- One list behind Discover: browse, search, filter and sort full public pages
-- (Chris approved the design and this function, 2026-12-23).
--
-- * sort 'popular': page_popularity() points less reports, as shuffle_feed.
-- * sort 'week', 'month', 'all': most saved, then most liked, in the last 7
--   days, 30 days or ever. Pages with neither follow, by popularity, so a quiet
--   week or a narrow search isn't empty. Starter pages (is_seed) are never
--   ranked by saves (PRD: no fake engagement); they come with the rest.
-- * sort 'newest': newest first, then starter pages.
-- * species: pages with that Pokemon, as pages_with_card. lang and
--   layout_filter work with or without it.
-- * period_saves and period_likes are filled only for pages ranked by them.
-- * bucket is 'personalized' for pages with the viewer's cards or interests
--   ("For you"). A label only: it never changes the order.
-- * Blocked creators are left out. The viewer's own pages are left out of
--   Popular unless they search.
--
-- Adds one function; no table or row changes. To undo:
-- drop function public.browse_pages(text, text, text, text, text[], integer, integer);

create function public.browse_pages(
  sort text default 'popular',
  species text default null,
  lang text default null,
  layout_filter text default null,
  interests text[] default '{}',
  page_size integer default 20,
  page_offset integer default 0
)
returns table (
  id uuid, creator_id uuid, creator_username text, title text, tags text[], layout text,
  published_at timestamptz, save_count integer, like_count integer, is_seed boolean,
  source_creator_username text, filled integer, owned integer, languages text[], capacity integer,
  grid jsonb, binder_id uuid, period_saves integer, period_likes integer, bucket text
)
language sql
stable
-- Definer: likes and saves are private to each user under RLS, and only their
-- counts leave this function. Blocks are applied here, not by RLS.
security definer
set search_path = ''
as $$
  with asked as (
    select btrim(public.normalize_search_text(species)) as q,
           sort in ('week', 'month', 'all') as by_period,
           case sort when 'week' then now() - interval '7 days'
                     when 'month' then now() - interval '30 days'
                     else '-infinity'::timestamptz end as starts
  ), saves as (
    select s.page_id, count(*)::integer as n
    from public.page_savers s, asked
    where asked.by_period and s.created_at >= asked.starts
    group by s.page_id
  ), likes as (
    select l.page_id, count(*)::integer as n
    from public.page_likes l, asked
    where asked.by_period and l.created_at >= asked.starts
    group by l.page_id
  ), listed as (
    select c.*, s.n as saves_then, l.n as likes_then,
           coalesce(pop.points, 0) - 2 * ln(1 + greatest(p.report_count, 0)) as points
    from public.public_page_cards c
    cross join asked
    join public.pages p on p.id = c.id
    left join public.page_popularity() pop on pop.page_id = c.id
    left join saves s on s.page_id = c.id and not c.is_seed
    left join likes l on l.page_id = c.id and not c.is_seed
    where public.page_is_full(c.filled, c.capacity)
      and not p.is_set_page
      and (lang is null or lang = any(c.languages))
      and (layout_filter is null or c.layout = layout_filter)
      and (asked.q <> '' or sort <> 'popular' or auth.uid() is null or c.creator_id <> auth.uid())
      and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = c.creator_id)
      and (asked.q = '' or exists (
        select 1 from public.slots sl
        where sl.page_id = c.id and sl.state <> 'empty'
          and (' ' || public.normalize_search_text(sl.card_snapshot->>'name') || ' ') like '% ' || asked.q || ' %'
      ))
    order by
      coalesce(s.n, 0) desc, coalesce(l.n, 0) desc,
      case when sort = 'newest' then c.is_seed end,
      case when sort = 'newest' then c.published_at end desc nulls last,
      points desc, c.published_at desc nulls last, c.id
    limit least(greatest(page_size, 1), 50)
    offset greatest(page_offset, 0)
  ), names as (
    select public.normalize_search_text(sl.card_snapshot->>'name') as name
    from public.slots sl join public.pages p on p.id = sl.page_id
    where p.owner_id = auth.uid() and sl.card_snapshot is not null
    union
    select public.normalize_search_text(i) from unnest(interests) i
  )
  select o.id, o.creator_id, o.creator_username, o.title, o.tags, o.layout, o.published_at,
         o.save_count, o.like_count, o.is_seed, o.source_creator_username, o.filled, o.owned,
         o.languages, o.capacity, o.grid, o.binder_id,
         case when o.saves_then is not null or o.likes_then is not null then coalesce(o.saves_then, 0) end,
         case when o.saves_then is not null or o.likes_then is not null then coalesce(o.likes_then, 0) end,
         case when exists (
           select 1 from public.slots sl
           join names n on n.name = public.normalize_search_text(sl.card_snapshot->>'name')
           where sl.page_id = o.id and n.name <> ''
         ) then 'personalized' end
  from listed o
  -- The same order again: a join after the limit doesn't keep it.
  order by
    coalesce(o.saves_then, 0) desc, coalesce(o.likes_then, 0) desc,
    case when sort = 'newest' then o.is_seed end,
    case when sort = 'newest' then o.published_at end desc nulls last,
    o.points desc, o.published_at desc nulls last, o.id
$$;

revoke all on function public.browse_pages(text, text, text, text, text[], integer, integer) from public;
grant execute on function public.browse_pages(text, text, text, text, text[], integer, integer) to anon, authenticated;
