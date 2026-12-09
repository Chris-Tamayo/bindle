-- Phase 4: publishing, public pages, search by card, shuffle feed
-- (PRD: search by card, shuffle feed, publishing, Ranking).

alter table public.pages
  add column is_seed boolean not null default false,
  add column moderation_status text not null default 'visible'
    check (moderation_status in ('visible', 'held', 'removed')),
  add column report_count integer not null default 0;

comment on column public.pages.is_seed is
  'Curated seed page (PRD Q8). Labeled internally; never given fake likes, saves or accounts.';

-- Public pages must also be visible to moderation.
drop policy "Public pages are readable" on public.pages;
create policy "Public pages are readable" on public.pages for select to anon, authenticated
  using (
    visibility = 'public' and deleted_at is null and moderation_status = 'visible'
    and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = pages.owner_id)
  );

create index slots_page_state on public.slots (page_id, state);

-- Ranking (PRD: Ranking) -----------------------------------------------------
-- score = 5*log1p(saves) + 2*log1p(likes) + recencyBoost + qualityBoost - reportPenalty
-- recencyBoost: up to 3, halving every 7 days, so new pages surface without
-- overwhelming saves. qualityBoost: up to 1 for a full page with title and tags.
create or replace function public.page_score(
  save_count integer, like_count integer, published_at timestamptz,
  filled integer, capacity integer, has_tags boolean, report_count integer,
  at timestamptz default now()
)
returns double precision
language sql
immutable
parallel safe
set search_path = ''
as $$
  select 5 * ln(1 + greatest(save_count, 0))
       + 2 * ln(1 + greatest(like_count, 0))
       + 3 * power(0.5, greatest(extract(epoch from (at - coalesce(published_at, at))) / 86400.0, 0) / 7)
       + 0.5 * (filled::double precision / greatest(capacity, 1)) + case when has_tags then 0.5 else 0 end
       - 2 * ln(1 + greatest(report_count, 0))
$$;

-- Public page cards ----------------------------------------------------------
-- One shape for every list of public pages (feed, search, profile).
create or replace view public.public_page_cards
with (security_invoker = true)
as
select
  p.id,
  p.owner_id as creator_id,
  pr.username as creator_username,
  p.title,
  p.description,
  p.tags,
  p.layout,
  p.published_at,
  p.save_count,
  p.like_count,
  p.is_seed,
  p.source_creator_id,
  src.username as source_creator_username,
  s.filled,
  s.owned,
  s.languages,
  case p.layout when 'pocket4' then 4 when 'pocket9' then 9 else 12 end as capacity,
  jsonb_build_object('layout', p.layout, 'slots', s.slots) as grid,
  public.page_score(p.save_count, p.like_count, p.published_at, s.filled,
    case p.layout when 'pocket4' then 4 when 'pocket9' then 9 else 12 end,
    cardinality(p.tags) > 0, p.report_count) as score
from public.pages p
join public.profiles pr on pr.id = p.owner_id
left join public.profiles src on src.id = p.source_creator_id
cross join lateral (
  select
    count(*) filter (where sl.state <> 'empty')::integer as filled,
    count(*) filter (where sl.state = 'owned')::integer as owned,
    coalesce(array_agg(distinct sl.card_snapshot->>'language') filter (where sl.card_snapshot is not null), '{}') as languages,
    coalesce(jsonb_agg(jsonb_build_object('card', sl.card_snapshot, 'state', sl.state) order by sl.position), '[]'::jsonb) as slots
  from public.slots sl where sl.page_id = p.id
) s
where p.visibility = 'public' and p.deleted_at is null and p.moderation_status = 'visible';

grant select on public.public_page_cards to anon, authenticated;

-- Publishing -------------------------------------------------------------------
-- Requires sign-in, a username, a title and at least one card (PRD: Publishing).
create or replace function public.publish_page(target uuid)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  page public.pages;
  published timestamptz;
begin
  if me is null then raise exception 'Sign in to publish.' using errcode = 'P0001'; end if;
  select * into page from public.pages where id = target and owner_id = me and deleted_at is null;
  if not found then raise exception 'Page not found.' using errcode = 'P0001'; end if;
  if (select username from public.profiles where id = me) is null then
    raise exception 'Choose a username before publishing.' using errcode = 'P0001';
  end if;
  if btrim(page.title) = '' then raise exception 'Add a title before publishing.' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.slots where page_id = target and state <> 'empty') then
    raise exception 'Add at least one card before publishing.' using errcode = 'P0001';
  end if;
  if page.moderation_status = 'removed' then
    raise exception 'This page was removed by moderation and can''t be published.' using errcode = 'P0001';
  end if;
  -- Rate limit: 20 publishes per day per user (PRD: Anti-gaming).
  if (select count(*) from public.pages where owner_id = me and published_at > now() - interval '1 day' and id <> target) >= 20 then
    raise exception 'You''ve published a lot today. Try again tomorrow.' using errcode = 'P0001';
  end if;

  update public.pages
     set visibility = 'public', published_at = coalesce(published_at, now())
   where id = target
  returning published_at into published;
  return published;
end;
$$;

-- Unpublish keeps the page and its counts; copies others made stay theirs.
create or replace function public.unpublish_page(target uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = 'P0001'; end if;
  update public.pages set visibility = 'private' where id = target and owner_id = auth.uid();
  if not found then raise exception 'Page not found.' using errcode = 'P0001'; end if;
end;
$$;

revoke all on function public.publish_page(uuid), public.unpublish_page(uuid) from public, anon;
grant execute on function public.publish_page(uuid), public.unpublish_page(uuid) to authenticated;

-- Search by card (PRD: Search by card) ----------------------------------------
-- exact: pages with this exact printing (catalog card id).
-- otherwise: pages with any card whose name contains the species name, e.g.
-- "Entei" matches "Entei", "Entei V" and "Entei & Raikou-GX".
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

-- Shuffle feed (PRD: Shuffle feed, Q17) -----------------------------------------
-- ~40% trending (score with last-7-days saves/likes), ~40% personalized (pages
-- with cards the viewer owns or wants, or species they name), ~20% new (recent,
-- low exposure). Interleaved so the same creator doesn't appear twice in a row.
-- `seen` holds page ids already shown this session; when nothing new is left,
-- the feed falls back to seed pages so it is never blank (Q29).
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
    where c.is_seed
    order by random()
    limit wanted;
  end if;
end;
$$;

grant execute on function public.shuffle_feed(uuid[], text[], integer) to anon, authenticated;

-- Creator profiles ---------------------------------------------------------------
create or replace function public.creator_profile(name text)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'id', pr.id,
    'username', pr.username,
    'joinedAt', pr.created_at,
    'pageCount', (select count(*) from public.public_page_cards c where c.creator_id = pr.id),
    'savesReceived', (select coalesce(sum(c.save_count), 0) from public.public_page_cards c where c.creator_id = pr.id),
    'likesReceived', (select coalesce(sum(c.like_count), 0) from public.public_page_cards c where c.creator_id = pr.id)
  )
  from public.profiles pr
  where pr.username = lower(name)
    and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = pr.id)
$$;

create or replace function public.creator_pages(creator uuid, page_size integer default 30, page_offset integer default 0)
returns setof public.public_page_cards
language sql
stable
security invoker
set search_path = ''
as $$
  select * from public.public_page_cards c
  where c.creator_id = creator
  order by c.published_at desc
  limit least(greatest(page_size, 1), 50) offset greatest(page_offset, 0)
$$;

grant execute on function public.creator_profile(text), public.creator_pages(uuid, integer, integer) to anon, authenticated;
