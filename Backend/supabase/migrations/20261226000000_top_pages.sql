-- Top pages on Discover: the most saved public pages this week, this month
-- and of all time. Automatic, nothing to set up (owner, 2026-12-15, instead
-- of weekly themes).
--
-- Rules (decisions.md, "Top pages"):
-- * Ranked by saves made in the period (page_saves.created_at), then likes
--   made in the period (page_likes.created_at), then newest.
-- * "week" is the last 7 days and "month" the last 30, so the lists never
--   empty out when a calendar week starts. "all" counts every save and like.
-- * Only pages with at least one save or like in the period are ranked.
-- * Seed pages are never ranked (PRD: no fake engagement on seed pages).
-- * Only pages in public_page_cards (public, live, visible to moderation),
--   minus creators the viewer blocked, as everywhere else.
-- * No new tables: an additive function only.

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
    select s.source_page_id as page_id, count(*)::integer as n
    from public.page_saves s, bounds
    where s.created_at >= bounds.starts
    group by s.source_page_id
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
    and (s.n is not null or l.n is not null)
    and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = c.creator_id)
  order by coalesce(s.n, 0) desc, coalesce(l.n, 0) desc, c.published_at desc, c.id
  limit least(greatest(page_size, 1), 50)
  offset greatest(page_offset, 0)
$$;

revoke all on function public.top_pages(text, integer, integer) from public;
grant execute on function public.top_pages(text, integer, integer) to anon, authenticated;
