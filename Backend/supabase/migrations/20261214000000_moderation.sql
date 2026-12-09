-- Phase 7: reports, blocking, moderation queue, suspensions and content
-- checks (PRD: Moderation and safety). No comments or DMs exist, so pages
-- and usernames are the only user-generated content.

alter table public.profiles
  add column is_admin boolean not null default false,
  add column suspended_until timestamptz;
comment on column public.profiles.is_admin is
  'Moderators. Set by the service role only (SQL editor); never from the app.';

-- Reports ------------------------------------------------------------------------
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid references public.profiles (id) on delete set null,
  target_type text not null check (target_type in ('page', 'user')),
  target_id uuid not null,
  reason text not null check (reason in ('spam', 'inappropriate', 'harassment', 'impersonation', 'copyright', 'other')),
  details text not null default '' check (char_length(details) <= 500),
  status text not null default 'open' check (status in ('open', 'actioned', 'dismissed')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewer_id uuid references public.profiles (id) on delete set null,
  review_note text
);
create index reports_open on public.reports (status, created_at) where status = 'open';
create index reports_target on public.reports (target_type, target_id);
-- One open report per reporter per target.
create unique index reports_one_open on public.reports (reporter_id, target_type, target_id) where status = 'open';

alter table public.reports enable row level security;
create policy "Reporters see their reports" on public.reports for select to authenticated using (reporter_id = auth.uid());
grant select on public.reports to authenticated;
grant all on public.reports to service_role;

-- Pages with this many distinct open reporters are held until reviewed.
create or replace function public.auto_hold_threshold()
returns integer language sql immutable set search_path = '' as $$ select 3 $$;

-- Suspended accounts can browse but not publish, like, save or report.
create or replace function public.assert_active()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  until timestamptz;
begin
  select suspended_until into until from public.profiles where id = auth.uid();
  if until is not null and until > now() then
    raise exception 'Your account is suspended until %. Contact support if you think this is a mistake.',
      to_char(until, 'Mon DD') using errcode = 'P0001';
  end if;
end;
$$;
revoke all on function public.assert_active() from public, anon, authenticated;

-- Every rate-limited action also checks the account isn't suspended.
create or replace function public.rate_limit(action_name text, per_hour integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  perform public.assert_active();
  if (select count(*) from public.action_log
       where user_id = me and action = action_name and created_at > now() - interval '1 hour') >= per_hour then
    raise exception 'You''re doing that a lot. Take a short break and try again.' using errcode = 'P0001';
  end if;
  insert into public.action_log (user_id, action) values (me, action_name);
  delete from public.action_log where user_id = me and created_at < now() - interval '1 day';
end;
$$;
revoke all on function public.rate_limit(text, integer) from public, anon, authenticated;

-- Report a page or a user. Reporting the same thing twice while open is a no-op.
create or replace function public.report_content(kind text, target uuid, why text, note text default '')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  owner uuid;
  reporters integer;
begin
  if me is null then raise exception 'Sign in to report.' using errcode = 'P0001'; end if;
  if kind = 'page' then
    select p.owner_id into owner from public.pages p where p.id = target and p.visibility = 'public' and p.deleted_at is null;
    if not found then raise exception 'This page isn''t available.' using errcode = 'P0001'; end if;
  elsif kind = 'user' then
    owner := target;
    if not exists (select 1 from public.profiles p where p.id = target) then
      raise exception 'This collector isn''t available.' using errcode = 'P0001';
    end if;
  else
    raise exception 'Unknown report type.' using errcode = 'P0001';
  end if;
  if owner = me then raise exception 'You can''t report yourself.' using errcode = 'P0001'; end if;
  perform public.rate_limit('report', 20);

  insert into public.reports (reporter_id, target_type, target_id, reason, details)
  values (me, kind, target, why, left(coalesce(note, ''), 500))
  on conflict do nothing;

  if kind = 'page' then
    select count(distinct r.reporter_id) into reporters from public.reports r
     where r.target_type = 'page' and r.target_id = target and r.status = 'open';
    update public.pages p
       set report_count = reporters,
           moderation_status = case
             when p.moderation_status = 'visible' and reporters >= public.auto_hold_threshold() then 'held'
             else p.moderation_status end
     where p.id = target;
  end if;
end;
$$;

-- Blocking ------------------------------------------------------------------------
-- Blocked creators' pages disappear from feed, search and profiles for the
-- blocker (existing policies), and neither side can like or save the other's.
create or replace function public.block_user(target uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in to block.' using errcode = 'P0001'; end if;
  if target = auth.uid() then raise exception 'You can''t block yourself.' using errcode = 'P0001'; end if;
  insert into public.blocks (blocker_id, blocked_id) values (auth.uid(), target) on conflict do nothing;
end;
$$;

create or replace function public.unblock_user(target uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.blocks where blocker_id = auth.uid() and blocked_id = target
$$;

create or replace function public.my_blocks()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'blockedAt', b.created_at)
                            order by b.created_at desc), '[]'::jsonb)
  from public.blocks b join public.profiles p on p.id = b.blocked_id
  where b.blocker_id = auth.uid()
$$;

-- Content checks -------------------------------------------------------------------
-- Profanity in a title, description or tag blocks publishing. Impersonation
-- terms are fine in page text ("Pokémon 151 favorites" is normal) and only
-- apply to usernames.
create or replace function public.content_problem(texts text[])
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when exists (
    select 1 from unnest(texts) t, public.blocked_username_terms b
    where b.reason = 'profanity' and lower(coalesce(t, '')) like '%' || b.term || '%'
  ) then 'Please remove language that breaks the community rules before publishing.' end
$$;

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
  problem text;
begin
  if me is null then raise exception 'Sign in to publish.' using errcode = 'P0001'; end if;
  perform public.assert_active();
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
  problem := public.content_problem(array[page.title, page.description] || page.tags);
  if problem is not null then raise exception '%', problem using errcode = 'P0001'; end if;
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

-- Moderation (admins only) ---------------------------------------------------------
create or replace function public.assert_admin()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not coalesce((select is_admin from public.profiles where id = auth.uid()), false) then
    raise exception 'Moderators only.' using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.assert_admin() from public, anon, authenticated;

-- Open reports grouped by target, held pages first, then most reported.
create or replace function public.moderation_queue()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.assert_admin();
  return coalesce((
    select jsonb_agg(q order by q."isHeld" desc, q."reportCount" desc, q."firstReportedAt")
    from (
      select r.target_type as "targetType", r.target_id as "targetId",
             count(distinct r.reporter_id)::integer as "reportCount",
             array_agg(distinct r.reason) as reasons,
             (array_remove(array_agg(nullif(r.details, '') order by r.created_at), null))[1:5] as details,
             min(r.created_at) as "firstReportedAt",
             coalesce(p.title, u.username) as title,
             coalesce(po.username, u.username) as "ownerUsername",
             coalesce(p.owner_id, u.id) as "ownerId",
             coalesce(p.moderation_status = 'held', false) as "isHeld",
             p.moderation_status as "moderationStatus"
      from public.reports r
      left join public.pages p on r.target_type = 'page' and p.id = r.target_id
      left join public.profiles po on po.id = p.owner_id
      left join public.profiles u on r.target_type = 'user' and u.id = r.target_id
      where r.status = 'open'
      group by r.target_type, r.target_id, p.title, p.owner_id, p.moderation_status, po.username, u.username, u.id
    ) q
  ), '[]'::jsonb);
end;
$$;

-- restore: visible again, reports dismissed. hold: hidden pending review.
-- remove: hidden for good (can't be republished), reports actioned, owner told.
create or replace function public.moderate_page(target uuid, action text, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  page public.pages;
begin
  perform public.assert_admin();
  select * into page from public.pages where id = target;
  if not found then raise exception 'Page not found.' using errcode = 'P0001'; end if;
  if action not in ('restore', 'hold', 'remove') then raise exception 'Unknown action.' using errcode = 'P0001'; end if;

  update public.pages
     set moderation_status = case action when 'restore' then 'visible' when 'hold' then 'held' else 'removed' end,
         visibility = case when action = 'remove' then 'private' else visibility end,
         report_count = case when action = 'restore' then 0 else report_count end
   where id = target;

  if action <> 'hold' then
    update public.reports
       set status = case when action = 'restore' then 'dismissed' else 'actioned' end,
           reviewed_at = now(), reviewer_id = auth.uid(), review_note = note
     where target_type = 'page' and target_id = target and status = 'open';
  end if;

  if action = 'remove' then
    insert into public.notifications (user_id, type, page_id, body)
    values (page.owner_id, 'moderation', target,
            'Your page “' || page.title || '” was removed for breaking the community rules.'
            || coalesce(' ' || note, ''));
  end if;
end;
$$;

-- Suspends a user for `days` (0 lifts it). Their public pages are held.
create or replace function public.suspend_user(target uuid, days integer, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_admin();
  if target = auth.uid() then raise exception 'You can''t suspend yourself.' using errcode = 'P0001'; end if;
  update public.profiles
     set suspended_until = case when days > 0 then now() + make_interval(days => days) end
   where id = target;
  if not found then raise exception 'Collector not found.' using errcode = 'P0001'; end if;
  if days > 0 then
    update public.pages set moderation_status = 'held'
     where owner_id = target and visibility = 'public' and moderation_status = 'visible';
    update public.reports
       set status = 'actioned', reviewed_at = now(), reviewer_id = auth.uid(), review_note = note
     where status = 'open' and ((target_type = 'user' and target_id = target)
        or (target_type = 'page' and target_id in (select id from public.pages where owner_id = target)));
    insert into public.notifications (user_id, type, body)
    values (target, 'moderation', 'Your account is suspended for ' || days || ' day' || case when days = 1 then '' else 's' end
            || ' for breaking the community rules.' || coalesce(' ' || note, ''));
  else
    update public.pages set moderation_status = 'visible'
     where owner_id = target and moderation_status = 'held';
  end if;
end;
$$;

-- A user report with nothing to act on.
create or replace function public.dismiss_reports(kind text, target uuid, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_admin();
  update public.reports
     set status = 'dismissed', reviewed_at = now(), reviewer_id = auth.uid(), review_note = note
   where target_type = kind and target_id = target and status = 'open';
end;
$$;

revoke all on function public.report_content(text, uuid, text, text), public.block_user(uuid), public.unblock_user(uuid),
  public.my_blocks(), public.moderation_queue(), public.moderate_page(uuid, text, text),
  public.suspend_user(uuid, integer, text), public.dismiss_reports(text, uuid, text) from public, anon;
grant execute on function public.report_content(text, uuid, text, text), public.block_user(uuid), public.unblock_user(uuid),
  public.my_blocks(), public.moderation_queue(), public.moderate_page(uuid, text, text),
  public.suspend_user(uuid, integer, text), public.dismiss_reports(text, uuid, text) to authenticated;
