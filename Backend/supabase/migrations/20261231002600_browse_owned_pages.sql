-- "My cards" on Discover moves to the server, with no page limit (Chris,
-- 2026-12-24: it should scale past 500 pages and scroll without end).
--
-- browse_pages gets one more argument, owned_ids: the catalog IDs of the cards
-- the viewer owns. Given, only pages with at least one of them are listed.
-- sort 'owned' puts the largest owned share of the page first, then Popular
-- order. The device sends the IDs, so it works signed out and counts a card
-- the moment it's marked. They are used for this one request and never stored.
--
-- It also ranks pages first and builds only the returned ones: before, every
-- request built every public page's grid. Everything else is as it was in
-- 20261231001800; without owned_ids the results are the same.
--
-- The old function is replaced, not kept beside this one, because two versions
-- would make calls ambiguous. Older app versions call it without owned_ids and
-- keep working. No table or row changes. To undo: drop this function and run
-- 20261231001800_browse_pages.sql again.

drop function public.browse_pages(text, text, text, text, text[], integer, integer);

create function public.browse_pages(
  sort text default 'popular',
  species text default null,
  lang text default null,
  layout_filter text default null,
  interests text[] default '{}',
  page_size integer default 20,
  page_offset integer default 0,
  owned_ids text[] default null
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
  with asked as materialized (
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
  ), mine as (
    select distinct i as card from unnest(owned_ids) i
  ), candidates as (
    -- The same pages as public_page_cards, before counting their pockets.
    select p.id, p.is_seed, p.published_at, p.report_count, public.layout_capacity(p.layout) as capacity
    from public.pages p cross join asked
    where p.visibility = 'public' and p.deleted_at is null and p.moderation_status = 'visible'
      and not p.is_set_page
      and (layout_filter is null or p.layout = layout_filter)
      and (asked.q <> '' or sort not in ('popular', 'owned') or auth.uid() is null or p.owner_id <> auth.uid())
      and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = p.owner_id)
  ), counted as (
    select c.id, c.is_seed, c.published_at, c.report_count,
           count(m.card)::double precision / count(*) as share
    from candidates c
    cross join asked
    join public.slots sl on sl.page_id = c.id and sl.state <> 'empty'
    left join mine m on m.card = sl.card_snapshot->>'id'
    group by c.id, c.is_seed, c.published_at, c.report_count, c.capacity, asked.q
    having public.page_is_full(count(*)::integer, c.capacity)
      and (owned_ids is null or count(m.card) > 0)
      and (lang is null or bool_or(sl.card_snapshot->>'language' = lang))
      and (asked.q = '' or bool_or(
        case when asked.q <> '' then
          (' ' || public.normalize_search_text(sl.card_snapshot->>'name') || ' ') like '% ' || asked.q || ' %'
        end))
  ), listed as (
    select c.id, s.n as saves_then, l.n as likes_then,
           row_number() over (order by
             case when sort = 'owned' then c.share end desc nulls last,
             coalesce(s.n, 0) desc, coalesce(l.n, 0) desc,
             case when sort = 'newest' then c.is_seed end,
             case when sort = 'newest' then c.published_at end desc nulls last,
             coalesce(pop.points, 0) - 2 * ln(1 + greatest(c.report_count, 0)) desc,
             c.published_at desc nulls last, c.id) as place
    from counted c
    left join public.page_popularity() pop on pop.page_id = c.id
    left join saves s on s.page_id = c.id and not c.is_seed
    left join likes l on l.page_id = c.id and not c.is_seed
    order by place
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
         case when r.saves_then is not null or r.likes_then is not null then coalesce(r.saves_then, 0) end,
         case when r.saves_then is not null or r.likes_then is not null then coalesce(r.likes_then, 0) end,
         case when exists (
           select 1 from public.slots sl
           join names n on n.name = public.normalize_search_text(sl.card_snapshot->>'name')
           where sl.page_id = o.id and n.name <> ''
         ) then 'personalized' end
  from listed r join public.public_page_cards o on o.id = r.id
  order by r.place
$$;

revoke all on function public.browse_pages(text, text, text, text, text[], integer, integer, text[]) from public;
grant execute on function public.browse_pages(text, text, text, text, text[], integer, integer, text[]) to anon, authenticated;
notify pgrst, 'reload schema';
