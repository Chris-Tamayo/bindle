-- Saved pages and binders (owner, 2026-12-15): Save is a bookmark you can
-- undo, for public pages and public binders, listed on Profile › Saved.
-- Copying a page into your own binder stays as it was (save_page, now shown
-- as "Add to my binder").
--
-- Rules (decisions.md, "Saved"):
-- * A binder is public while it has at least one public page, and only its
--   public pages show. There is no separate binder visibility setting.
-- * save_count is the number of distinct people who saved (bookmarked) or
--   copied a page. Unsaving lowers it unless that person also copied the
--   page; deleting a copy still never lowers it (page_saves rows stay).
-- * Top pages and the monthly leaderboard count saves the same way: one per
--   person per page, at the first time they saved or copied it.
-- * Your own pages and binders can't be saved. Blocked creators, removed and
--   held pages drop out of Saved without deleting the bookmark, so they come
--   back if the page is published or visible again.
-- * Bookmarks are private: only their owner reads them (RLS), and clients
--   change them only through bookmark_page / bookmark_binder.

-- Tables ---------------------------------------------------------------------
create table public.page_bookmarks (
  user_id uuid not null references public.profiles (id) on delete cascade,
  page_id uuid not null references public.pages (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, page_id)
);
create index page_bookmarks_user on public.page_bookmarks (user_id, created_at desc);
create index page_bookmarks_page on public.page_bookmarks (page_id, created_at);

create table public.binder_bookmarks (
  user_id uuid not null references public.profiles (id) on delete cascade,
  binder_id uuid not null references public.binders (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, binder_id)
);
create index binder_bookmarks_user on public.binder_bookmarks (user_id, created_at desc);

alter table public.page_bookmarks enable row level security;
alter table public.binder_bookmarks enable row level security;
create policy "Users see their saved pages" on public.page_bookmarks for select to authenticated using (user_id = auth.uid());
create policy "Users see their saved binders" on public.binder_bookmarks for select to authenticated using (user_id = auth.uid());
grant select on public.page_bookmarks, public.binder_bookmarks to authenticated;
grant all on public.page_bookmarks, public.binder_bookmarks to service_role;

-- Public pages carry their binder, so a page links to it -----------------------
-- As in 20261225000000_sixteen_pocket_pages.sql, with binder_id appended.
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
  public.layout_capacity(p.layout) as capacity,
  jsonb_build_object('layout', p.layout, 'slots', s.slots) as grid,
  public.page_score(p.save_count, p.like_count, p.published_at, s.filled,
    public.layout_capacity(p.layout),
    cardinality(p.tags) > 0, p.report_count) as score,
  p.binder_id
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

-- Who saved a page: one row per person, at the first time they saved or copied it.
create or replace view public.page_savers
with (security_invoker = true)
as
select page_id, user_id, min(created_at) as created_at
from (
  select source_page_id as page_id, user_id, created_at from public.page_saves
  union all
  select page_id, user_id, created_at from public.page_bookmarks
) s
group by page_id, user_id;
revoke all on public.page_savers from public, anon, authenticated;

create or replace function public.recount_saves(target uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  total integer;
begin
  select count(*) into total from public.page_savers where page_id = target;
  update public.pages set save_count = total where id = target and save_count <> total;
  return total;
end;
$$;
revoke all on function public.recount_saves(uuid) from public, anon, authenticated;

-- A public binder as Discover, Profile and Saved show it, or null when it
-- isn't public (no visible public page) or its owner and the caller blocked
-- each other. Definer: binders are private to their owner under RLS; only
-- public fields leave.
create or replace function public.public_binder_json(target uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', b.id,
    'title', b.title,
    'description', b.description,
    'creatorId', b.owner_id,
    'creatorUsername', pr.username,
    'pageCount', stats.pages,
    'updatedAt', stats.latest,
    'cover', (select c.grid from public.public_page_cards c where c.binder_id = b.id
              order by (select p.sort_order from public.pages p where p.id = c.id), c.id limit 1)
  )
  from public.binders b
  join public.profiles pr on pr.id = b.owner_id
  cross join lateral (
    select count(*)::integer as pages, max(c.published_at) as latest
    from public.public_page_cards c where c.binder_id = b.id
  ) stats
  where b.id = target and b.deleted_at is null and b.archived_at is null and stats.pages > 0
    and not exists (select 1 from public.blocks bl
                     where (bl.blocker_id = auth.uid() and bl.blocked_id = b.owner_id)
                        or (bl.blocker_id = b.owner_id and bl.blocked_id = auth.uid()))
$$;
revoke all on function public.public_binder_json(uuid) from public;
grant execute on function public.public_binder_json(uuid) to anon, authenticated;

-- One public binder with its public pages in binder order, and whether the
-- caller saved it.
create or replace function public.public_binder(target uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select public.public_binder_json(target) || jsonb_build_object(
    'saved', exists (select 1 from public.binder_bookmarks k where k.user_id = auth.uid() and k.binder_id = target),
    'pages', coalesce((
      select jsonb_agg(to_jsonb(c) - 'score' - 'description' - 'source_creator_id' order by p.sort_order, c.id)
      from public.public_page_cards c join public.pages p on p.id = c.id
      where c.binder_id = target), '[]'::jsonb)
  )
  where public.public_binder_json(target) is not null
$$;

-- A creator's public binders, most recently published first.
create or replace function public.creator_binders(creator uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(j order by j ->> 'updatedAt' desc, j ->> 'id'), '[]'::jsonb)
  from (
    select public.public_binder_json(b.id) as j
    from public.binders b
    where b.owner_id = creator and b.deleted_at is null
  ) x
  where j is not null
$$;

-- Save / unsave a page --------------------------------------------------------
-- Returns { saved, saveCount }.
create or replace function public.bookmark_page(target uuid, saved boolean default true)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  page public.pages;
  total integer;
begin
  if me is null then raise exception 'Sign in to save pages.' using errcode = 'P0001'; end if;
  if saved then
    page := public.interactable_page(target);
    if page.owner_id = me then
      raise exception 'This is your page.' using errcode = 'P0001';
    end if;
    perform public.rate_limit('bookmark', 300);
    insert into public.page_bookmarks (user_id, page_id) values (me, page.id) on conflict do nothing;
  else
    -- Unsaving always works, even after the page went private or was removed.
    delete from public.page_bookmarks where user_id = me and page_id = target;
  end if;
  total := public.recount_saves(target);
  return jsonb_build_object('saved', saved, 'saveCount', coalesce(total, 0));
end;
$$;

-- Save / unsave a binder ------------------------------------------------------
-- Returns { saved }.
create or replace function public.bookmark_binder(target uuid, saved boolean default true)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  if me is null then raise exception 'Sign in to save binders.' using errcode = 'P0001'; end if;
  if saved then
    if exists (select 1 from public.binders where id = target and owner_id = me) then
      raise exception 'This is your binder.' using errcode = 'P0001';
    end if;
    if public.public_binder_json(target) is null then
      raise exception 'This binder isn''t available.' using errcode = 'P0001';
    end if;
    perform public.rate_limit('bookmark', 300);
    insert into public.binder_bookmarks (user_id, binder_id) values (me, target) on conflict do nothing;
  else
    delete from public.binder_bookmarks where user_id = me and binder_id = target;
  end if;
  return jsonb_build_object('saved', saved);
end;
$$;

-- Profile › Saved: the caller's saved pages and binders that are still
-- public, newest save first. Saved binders list without their pages; open
-- one with public_binder.
create or replace function public.my_saved()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'pages', coalesce((
      select jsonb_agg(to_jsonb(c) - 'score' - 'description' - 'source_creator_id' order by k.created_at desc, c.id)
      from public.page_bookmarks k
      join public.public_page_cards c on c.id = k.page_id
      where k.user_id = auth.uid()
        and not exists (select 1 from public.blocks bl
                         where (bl.blocker_id = auth.uid() and bl.blocked_id = c.creator_id)
                            or (bl.blocker_id = c.creator_id and bl.blocked_id = auth.uid()))), '[]'::jsonb),
    'binders', coalesce((
      select jsonb_agg(j order by created_at desc)
      from (
        select public.public_binder_json(k.binder_id) as j, k.created_at
        from public.binder_bookmarks k where k.user_id = auth.uid()
      ) x where j is not null), '[]'::jsonb)
  )
$$;

-- Button state gains "bookmarked" ----------------------------------------------
-- As in 20261212000000_likes_saves_notifications.sql: "saved" still means
-- copied (page_saves); "bookmarked" is the Save bookmark.
create or replace function public.my_page_state(page_ids uuid[])
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'liked', coalesce((select jsonb_agg(page_id) from public.page_likes
                       where user_id = auth.uid() and page_id = any(page_ids)), '[]'::jsonb),
    'saved', coalesce((select jsonb_agg(source_page_id) from public.page_saves
                       where user_id = auth.uid() and source_page_id = any(page_ids)), '[]'::jsonb),
    'bookmarked', coalesce((select jsonb_agg(page_id) from public.page_bookmarks
                            where user_id = auth.uid() and page_id = any(page_ids)), '[]'::jsonb)
  )
$$;

revoke all on function public.bookmark_page(uuid, boolean), public.bookmark_binder(uuid, boolean), public.my_saved()
  from public, anon;
grant execute on function public.bookmark_page(uuid, boolean), public.bookmark_binder(uuid, boolean), public.my_saved()
  to authenticated;
revoke all on function public.public_binder(uuid), public.creator_binders(uuid) from public;
grant execute on function public.public_binder(uuid), public.creator_binders(uuid) to anon, authenticated;

-- Copy into my binder: as in 20261212000000_likes_saves_notifications.sql, with save_count from recount_saves
-- (savers who bookmarked or copied).
create or replace function public.save_page(source uuid, copy_id uuid, binder uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  page public.pages;
  credited uuid;
  counted boolean := false;
  inserted integer := 0;
  total integer;
  recent record;
  copied public.pages;
begin
  if me is null then raise exception 'Sign in to save pages.' using errcode = 'P0001'; end if;
  if (select username from public.profiles where id = me) is null then
    raise exception 'Choose a username before saving pages.' using errcode = 'P0001';
  end if;
  page := public.interactable_page(source);
  if page.owner_id = me then
    raise exception 'This is your page. Use Duplicate to copy it.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.binders b where b.id = binder and b.owner_id = me and b.deleted_at is null) then
    raise exception 'Choose one of your binders.' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.pages where id = copy_id) then
    raise exception 'That copy already exists.' using errcode = 'P0001';
  end if;
  perform public.rate_limit('save', 100);

  credited := coalesce(page.source_creator_id, page.owner_id);

  insert into public.pages (id, binder_id, owner_id, title, description, layout, tags, sort_order,
                            source_page_id, source_creator_id)
  values (copy_id, binder, me, page.title, page.description, page.layout, page.tags,
          coalesce((select max(sort_order) + 1 from public.pages where binder_id = binder and deleted_at is null), 0),
          page.id, case when credited = me then null else credited end)
  returning * into copied;

  insert into public.slots (page_id, position, card_id, card_snapshot, state)
  select copy_id, s.position, s.card_id, s.card_snapshot,
         case when s.state = 'empty' then 'empty' else 'wanted' end
  from public.slots s where s.page_id = page.id;

  -- Self-copy loop: saving someone's copy of your own page doesn't count.
  if credited <> me then
    insert into public.page_saves (user_id, source_page_id, copied_page_id)
    values (me, page.id, copy_id)
    on conflict (user_id, source_page_id) do nothing;
    get diagnostics inserted = row_count;
    counted := inserted > 0;
  end if;

  total := public.recount_saves(page.id);

  if counted then
    -- Aggregate: fold into an unread "saved your page" from the last day.
    select id into recent from public.notifications
     where user_id = page.owner_id and type = 'page_saved' and page_id = page.id
       and read_at is null and updated_at > now() - interval '1 day'
     order by updated_at desc limit 1;
    if found then
      update public.notifications
         set event_count = event_count + 1, actor_id = me, updated_at = now()
       where id = recent.id;
    else
      insert into public.notifications (user_id, type, actor_id, page_id) values (page.owner_id, 'page_saved', me, page.id);
    end if;
    perform public.notify_milestone(page.owner_id, 'saves_milestone', page.id, total);
  end if;

  return jsonb_build_object(
    'counted', counted,
    'saveCount', total,
    'page', jsonb_build_object(
      'id', copied.id, 'binderId', copied.binder_id, 'title', copied.title, 'description', copied.description,
      'tags', to_jsonb(copied.tags), 'sortOrder', copied.sort_order,
      'updatedAt', copied.updated_at, 'deletedAt', null,
      'sourcePageId', copied.source_page_id,
      'sourceCreatorUsername', (select username from public.profiles where id = copied.source_creator_id),
      'grid', jsonb_build_object('layout', copied.layout, 'slots', coalesce((
        select jsonb_agg(jsonb_build_object('card', s.card_snapshot, 'state', s.state) order by s.position)
        from public.slots s where s.page_id = copied.id), '[]'::jsonb)))
  );
end;
$$;

-- Leaderboard: as in 20261212000000_likes_saves_notifications.sql, with saves from page_savers.
create or replace function public.monthly_leaderboard(month_start date default null, page_size integer default 50)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with bounds as (
    select coalesce(date_trunc('month', month_start::timestamp), date_trunc('month', now() at time zone 'utc')) at time zone 'utc' as starts
  ), saves as (
    select p.owner_id, count(*)::integer as n
    from public.page_savers s join public.pages p on p.id = s.page_id, bounds
    where s.created_at >= bounds.starts and s.created_at < bounds.starts + interval '1 month' and not p.is_seed
    group by p.owner_id
  ), likes as (
    select p.owner_id, count(*)::integer as n
    from public.page_likes l join public.pages p on p.id = l.page_id, bounds
    where l.created_at >= bounds.starts and l.created_at < bounds.starts + interval '1 month' and not p.is_seed
    group by p.owner_id
  ), ranked as (
    select pr.id, pr.username, coalesce(s.n, 0) as saves, coalesce(l.n, 0) as likes,
           rank() over (order by coalesce(s.n, 0) desc, coalesce(l.n, 0) desc) as rank
    from public.profiles pr
    left join saves s on s.owner_id = pr.id
    left join likes l on l.owner_id = pr.id
    where pr.username is not null and (s.n is not null or l.n is not null)
      and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = pr.id)
  )
  select jsonb_build_object(
    'month', (select starts from bounds),
    'entries', coalesce((
      select jsonb_agg(jsonb_build_object(
        'rank', r.rank, 'username', r.username, 'saves', r.saves, 'likes', r.likes,
        'bestPageTitle', (select c.title from public.public_page_cards c where c.creator_id = r.id
                          order by c.save_count desc, c.like_count desc limit 1)
      ) order by r.rank, r.username)
      from (select * from ranked order by rank, username limit least(greatest(page_size, 1), 100)) r
    ), '[]'::jsonb)
  )
$$;

-- Top pages: as in 20261226000000_top_pages.sql, with saves from page_savers.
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
    and (s.n is not null or l.n is not null)
    and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = c.creator_id)
  order by coalesce(s.n, 0) desc, coalesce(l.n, 0) desc, c.published_at desc, c.id
  limit least(greatest(page_size, 1), 50)
  offset greatest(page_offset, 0)
$$;

-- Analytics: Save and Save binder (as in 20261223000000_scan_events.sql, plus two).
create or replace function public.analytics_event_names()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array[
    'onboarding_completed', 'binder_created', 'page_created', 'page_published',
    'card_searched', 'card_pages_viewed', 'feed_viewed', 'feed_page_impression',
    'page_liked', 'page_saved', 'slot_marked_owned', 'wishlist_viewed',
    'master_set_created', 'paywall_viewed', 'subscription_started', 'subscription_restored',
    'report_submitted', 'user_blocked', 'cost_to_complete_viewed', 'app_opened',
    'scan_started', 'scan_matched', 'scan_added',
    'page_bookmarked', 'binder_bookmarked'
  ];
$$;
