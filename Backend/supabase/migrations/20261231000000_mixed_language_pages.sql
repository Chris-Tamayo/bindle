-- EN / JP filter on pages (owner, 2026-12-22): a page matches a language when
-- at least one of its cards is in it, so a page that mixes English and Japanese
-- shows under both. Before, only pages entirely in that language matched.
--
-- pages_with_card is redefined from 20261228000000_discover_tabs.sql with only
-- the lang condition changed. No tables or data change.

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
    and (lang is null or lang = any(c.languages))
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
