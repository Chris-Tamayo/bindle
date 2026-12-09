-- Phase 5: likes, saves (copies), credit, notifications, leaderboard
-- (PRD: likes, saves, copies and credit; Notifications; Data model).

-- Likes ------------------------------------------------------------------------
create table public.page_likes (
  user_id uuid not null references public.profiles (id) on delete cascade,
  page_id uuid not null references public.pages (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, page_id)
);
create index page_likes_page on public.page_likes (page_id, created_at);

-- Saves --------------------------------------------------------------------------
-- One row per distinct saver of a source page; it is what save_count counts.
-- Save count rule (PRD: Definitions): deleting a copy does NOT decrement the
-- count. It records that a collector found the page worth copying. Only
-- moderation (or the saver deleting their account) removes a save.
-- Saves of your own page, or of a copy of your own page (a self-copy loop),
-- are never recorded here: they make a copy but don't count.
create table public.page_saves (
  user_id uuid not null references public.profiles (id) on delete cascade,
  source_page_id uuid not null references public.pages (id) on delete cascade,
  copied_page_id uuid references public.pages (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (user_id, source_page_id)
);
create index page_saves_source on public.page_saves (source_page_id, created_at);
create index page_saves_month on public.page_saves (created_at);

-- Rate limits (PRD: Anti-gaming) ------------------------------------------------
create table public.action_log (
  user_id uuid not null references public.profiles (id) on delete cascade,
  action text not null,
  created_at timestamptz not null default now()
);
create index action_log_recent on public.action_log (user_id, action, created_at);

-- Raises a friendly error when the caller has done `action` too often in the
-- last hour, otherwise records it. Limits are generous for real collectors.
create or replace function public.rate_limit(action_name text, per_hour integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  if (select count(*) from public.action_log
       where user_id = me and action = action_name and created_at > now() - interval '1 hour') >= per_hour then
    raise exception 'You''re doing that a lot. Take a short break and try again.' using errcode = 'P0001';
  end if;
  insert into public.action_log (user_id, action) values (me, action_name);
  -- Keep the log small.
  delete from public.action_log where user_id = me and created_at < now() - interval '1 day';
end;
$$;
revoke all on function public.rate_limit(text, integer) from public, anon, authenticated;

-- Notifications -------------------------------------------------------------------
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  type text not null check (type in ('page_saved', 'likes_milestone', 'saves_milestone', 'leaderboard', 'moderation')),
  actor_id uuid references public.profiles (id) on delete set null,
  page_id uuid references public.pages (id) on delete cascade,
  -- How many events this row stands for ("@ash and 4 others saved your page").
  event_count integer not null default 1,
  milestone integer,
  body text,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index notifications_user on public.notifications (user_id, updated_at desc);
-- A milestone is announced once per page.
create unique index notifications_milestone_once on public.notifications (user_id, type, page_id, milestone)
  where milestone is not null;

alter table public.page_likes enable row level security;
alter table public.page_saves enable row level security;
alter table public.action_log enable row level security;
alter table public.notifications enable row level security;

-- Clients read their own rows; all writes go through the functions below.
create policy "Users see their likes" on public.page_likes for select to authenticated using (user_id = auth.uid());
create policy "Users see their saves" on public.page_saves for select to authenticated using (user_id = auth.uid());
create policy "Users see their notifications" on public.notifications for select to authenticated using (user_id = auth.uid());
grant select on public.page_likes, public.page_saves, public.notifications to authenticated;
grant all on public.page_likes, public.page_saves, public.action_log, public.notifications to service_role;

-- Milestones: 10, 50, 100, 250, 500, 1000, then every 1000.
create or replace function public.is_milestone(n integer)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select n in (10, 50, 100, 250, 500) or (n >= 1000 and n % 1000 = 0)
$$;

create or replace function public.notify_milestone(owner uuid, kind text, page uuid, n integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.is_milestone(n) then
    insert into public.notifications (user_id, type, page_id, milestone)
    values (owner, kind, page, n)
    on conflict (user_id, type, page_id, milestone) where milestone is not null do nothing;
  end if;
end;
$$;
revoke all on function public.notify_milestone(uuid, text, uuid, integer) from public, anon, authenticated;

-- A page another user may like or save: public, live, not blocked either way.
create or replace function public.interactable_page(target uuid)
returns public.pages
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  page public.pages;
begin
  select * into page from public.pages
   where id = target and visibility = 'public' and deleted_at is null and moderation_status = 'visible';
  if not found
     or exists (select 1 from public.blocks b
                 where (b.blocker_id = me and b.blocked_id = page.owner_id)
                    or (b.blocker_id = page.owner_id and b.blocked_id = me)) then
    raise exception 'This page isn''t available.' using errcode = 'P0001';
  end if;
  return page;
end;
$$;
revoke all on function public.interactable_page(uuid) from public, anon, authenticated;

-- Like / unlike ---------------------------------------------------------------
-- Returns { liked, likeCount }. Liking your own page is refused so it can't
-- inflate counts. like_count is recounted in the same transaction.
create or replace function public.like_page(target uuid, liked boolean default true)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  page public.pages;
  total integer;
  inserted integer := 0;
begin
  if me is null then raise exception 'Sign in to like pages.' using errcode = 'P0001'; end if;
  page := public.interactable_page(target);
  if page.owner_id = me then raise exception 'You can''t like your own page.' using errcode = 'P0001'; end if;
  perform public.rate_limit('like', 300);

  if liked then
    insert into public.page_likes (user_id, page_id) values (me, target) on conflict do nothing;
    get diagnostics inserted = row_count;
  else
    delete from public.page_likes where user_id = me and page_id = target;
  end if;

  select count(*) into total from public.page_likes where page_id = target;
  update public.pages set like_count = total where id = target;
  if inserted > 0 then perform public.notify_milestone(page.owner_id, 'likes_milestone', target, total); end if;
  return jsonb_build_object('liked', liked, 'likeCount', total);
end;
$$;

-- Save / copy -------------------------------------------------------------------
-- Copies a public page into a binder the caller owns (the device makes the
-- copy's id, like every other page). Every copied slot starts as wanted, even
-- if the creator owned it. The copy keeps source_page_id and
-- source_creator_id ("Inspired by @creator"); for a copy of a copy, credit
-- goes to the original creator. Returns the copy in sync payload shape plus
-- the source's new saveCount and whether this save counted.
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

  select count(*) into total from public.page_saves where source_page_id = page.id;
  update public.pages set save_count = total where id = page.id;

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

-- Which of these pages the caller liked or saved, for button state.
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
                       where user_id = auth.uid() and source_page_id = any(page_ids)), '[]'::jsonb)
  )
$$;

-- Notifications inbox -------------------------------------------------------------
create or replace function public.my_notifications(page_size integer default 50)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(to_jsonb(n) order by n."updatedAt" desc), '[]'::jsonb)
  from (
    select x.id, x.type, x.event_count as "eventCount", x.milestone, x.body,
           a.username as "actorUsername", x.page_id as "pageId", p.title as "pageTitle",
           x.read_at as "readAt", x.updated_at as "updatedAt"
    from public.notifications x
    left join public.profiles a on a.id = x.actor_id
    left join public.pages p on p.id = x.page_id
    where x.user_id = auth.uid()
      and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = x.actor_id)
    order by x.updated_at desc
    limit least(greatest(page_size, 1), 100)
  ) n
$$;

create or replace function public.mark_notifications_read()
returns void
language sql
security definer
set search_path = ''
as $$
  update public.notifications set read_at = now() where user_id = auth.uid() and read_at is null
$$;

-- Leaderboard (PRD: Creator incentives) ------------------------------------------
-- Creators ranked by counted saves their pages received in a calendar month
-- (UTC), likes received that month as the tie-breaker. Distinct users only:
-- page_saves and page_likes allow one row per user per page.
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
    from public.page_saves s join public.pages p on p.id = s.source_page_id, bounds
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

-- Creator profile gains the best-performing page (PRD: Creator incentives).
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
    'likesReceived', (select coalesce(sum(c.like_count), 0) from public.public_page_cards c where c.creator_id = pr.id),
    'bestPageTitle', (select c.title from public.public_page_cards c where c.creator_id = pr.id
                      order by c.save_count desc, c.like_count desc, c.published_at desc limit 1)
  )
  from public.profiles pr
  where pr.username = lower(name)
    and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = pr.id)
$$;

-- Sync carries attribution so every device shows "Inspired by @creator".
create or replace function public.my_changes(since timestamptz default '-infinity')
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'binders', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', b.id, 'title', b.title, 'description', b.description, 'defaultLayout', b.default_layout,
        'languageFocus', b.language_focus, 'sortOrder', b.sort_order, 'archivedAt', b.archived_at,
        'updatedAt', b.updated_at, 'deletedAt', b.deleted_at) order by b.updated_at)
      from public.binders b where b.owner_id = auth.uid() and b.updated_at > since), '[]'::jsonb),
    'pages', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'binderId', p.binder_id, 'title', p.title, 'description', p.description,
        'tags', to_jsonb(p.tags), 'sortOrder', p.sort_order, 'updatedAt', p.updated_at, 'deletedAt', p.deleted_at,
        'sourcePageId', p.source_page_id,
        'sourceCreatorUsername', (select pr.username from public.profiles pr where pr.id = p.source_creator_id),
        'grid', jsonb_build_object('layout', p.layout, 'slots', coalesce((
          select jsonb_agg(jsonb_build_object('card', s.card_snapshot, 'state', s.state) order by s.position)
          from public.slots s where s.page_id = p.id), '[]'::jsonb))) order by p.updated_at)
      from public.pages p where p.owner_id = auth.uid() and p.updated_at > since), '[]'::jsonb),
    'serverTime', now()
  )
$$;

revoke all on function public.like_page(uuid, boolean), public.save_page(uuid, uuid, uuid),
  public.my_page_state(uuid[]), public.my_notifications(integer), public.mark_notifications_read()
  from public, anon;
grant execute on function public.like_page(uuid, boolean), public.save_page(uuid, uuid, uuid),
  public.my_page_state(uuid[]), public.my_notifications(integer), public.mark_notifications_read()
  to authenticated;
grant execute on function public.monthly_leaderboard(date, integer) to anon, authenticated;
