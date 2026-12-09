-- Phase 8: first-party product analytics and crash reports (PRD: Analytics
-- and privacy, Success metrics). No third-party SDKs or ad trackers. Events
-- carry a random per-install ID that the app resets on account deletion, and
-- rows tied to an account are deleted with it (on delete cascade).

create table public.analytics_events (
  id bigint generated always as identity primary key,
  install_id uuid not null,
  user_id uuid references auth.users (id) on delete cascade,
  name text not null,
  properties jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null,
  received_at timestamptz not null default now(),
  app_version text,
  os_version text
);
create index analytics_events_name_time on public.analytics_events (name, occurred_at);
create index analytics_events_install on public.analytics_events (install_id, received_at);
create index analytics_events_user on public.analytics_events (user_id) where user_id is not null;
alter table public.analytics_events enable row level security;

create table public.crash_reports (
  id bigint generated always as identity primary key,
  install_id uuid not null,
  user_id uuid references auth.users (id) on delete cascade,
  app_version text,
  os_version text,
  payload jsonb not null,
  received_at timestamptz not null default now()
);
create index crash_reports_install on public.crash_reports (install_id, received_at);
create index crash_reports_user on public.crash_reports (user_id) where user_id is not null;
alter table public.crash_reports enable row level security;
revoke all on table public.analytics_events, public.crash_reports from anon, authenticated;
-- No policies: both tables are written only through the functions below and
-- read only by admins through product_metrics().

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
    'report_submitted', 'user_blocked', 'cost_to_complete_viewed', 'app_opened'
  ];
$$;

-- Accepts a batch of up to 100 events from one install. Unknown names and
-- oversized properties are dropped, not stored. Returns how many were kept.
create or replace function public.track_events(install uuid, events jsonb, app_version text default null, os_version text default null)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  kept integer;
begin
  if install is null or jsonb_typeof(events) <> 'array' then
    raise exception 'Invalid analytics batch.' using errcode = '22023';
  end if;
  if jsonb_array_length(events) > 100 then
    raise exception 'Too many events in one batch.' using errcode = '22023';
  end if;
  -- Generous daily cap per install so a runaway client can't flood the table.
  if (select count(*) from public.analytics_events
       where install_id = install and received_at > now() - interval '1 day') >= 5000 then
    return 0;
  end if;

  insert into public.analytics_events (install_id, user_id, name, properties, occurred_at, app_version, os_version)
  select install, auth.uid(), e ->> 'name',
         coalesce(case when jsonb_typeof(e -> 'properties') = 'object' then e -> 'properties' end, '{}'::jsonb),
         least(greatest(coalesce((e ->> 'occurredAt')::timestamptz, now()), now() - interval '30 days'), now()),
         left(app_version, 32), left(os_version, 32)
  from jsonb_array_elements(events) e
  where e ->> 'name' = any (public.analytics_event_names())
    and octet_length(coalesce(e -> 'properties', '{}'::jsonb)::text) <= 2048;
  get diagnostics kept = row_count;
  return kept;
exception
  when invalid_datetime_format or datetime_field_overflow then
    raise exception 'Invalid event time.' using errcode = '22023';
end;
$$;
revoke all on function public.track_events(uuid, jsonb, text, text) from public;
grant execute on function public.track_events(uuid, jsonb, text, text) to anon, authenticated;

-- One MetricKit diagnostic payload (crashes, hangs). Capped at 20 a day and
-- 256 KB each per install.
create or replace function public.report_crash(install uuid, payload jsonb, app_version text default null, os_version text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if install is null or payload is null or jsonb_typeof(payload) <> 'object' then
    raise exception 'Invalid crash report.' using errcode = '22023';
  end if;
  if octet_length(payload::text) > 262144 then
    raise exception 'Crash report too large.' using errcode = '22023';
  end if;
  if (select count(*) from public.crash_reports
       where install_id = install and received_at > now() - interval '1 day') >= 20 then
    return;
  end if;
  insert into public.crash_reports (install_id, user_id, app_version, os_version, payload)
  values (install, auth.uid(), left(app_version, 32), left(os_version, 32), payload);
end;
$$;
revoke all on function public.report_crash(uuid, jsonb, text, text) from public;
grant execute on function public.report_crash(uuid, jsonb, text, text) to anon, authenticated;

-- The 90-day gate and success metrics, for admins (PRD Q5, Q27).
-- Save rate = installs that saved a page / installs that viewed the feed.
create or replace function public.product_metrics(since timestamptz default now() - interval '30 days')
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  result jsonb;
begin
  perform public.assert_admin();
  with window_events as (
    select * from public.analytics_events where occurred_at >= since
  ),
  counts as (
    select name, count(*) as events, count(distinct install_id) as installs
    from window_events group by name
  ),
  viewers as (select count(distinct install_id) as n from window_events where name = 'feed_viewed'),
  savers as (select count(distinct install_id) as n from window_events where name = 'page_saved')
  select jsonb_build_object(
    'since', since,
    'installs', (select count(distinct install_id) from window_events),
    'saveRate', case when (select n from viewers) = 0 then null
                     else round((select n from savers)::numeric / (select n from viewers), 4) end,
    'crashes', (select count(*) from public.crash_reports where received_at >= since),
    'reportsPerPublishedPage', (
      select case when count(*) = 0 then null
                  else round((select count(*) from public.reports where created_at >= since)::numeric / count(*), 4) end
      from public.pages where visibility = 'public' and deleted_at is null),
    'events', coalesce((select jsonb_object_agg(name, jsonb_build_object('events', events, 'installs', installs)) from counts),
                       '{}'::jsonb)
  ) into result;
  return result;
end;
$$;
revoke all on function public.product_metrics(timestamptz) from public, anon;
grant execute on function public.product_metrics(timestamptz) to authenticated;

-- Raw events are kept 13 months, crash reports 90 days.
create or replace function public.purge_old_telemetry()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.analytics_events where received_at < now() - interval '13 months';
  delete from public.crash_reports where received_at < now() - interval '90 days';
$$;
revoke all on function public.purge_old_telemetry() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'purge-old-telemetry';
    perform cron.schedule('purge-old-telemetry', '15 7 * * *', 'select public.purge_old_telemetry()');
  end if;
end;
$$;
