-- Analytics and crash reports (PRD: Analytics and privacy): anyone can send
-- events through track_events, nobody can read them directly, unknown events
-- are dropped, and account deletion removes the account's rows.
\set ON_ERROR_STOP 1
begin;

insert into auth.users (id) values
  ('11111111-1111-1111-1111-111111111111'),  -- ash
  ('55555555-5555-5555-5555-555555555555');  -- oak: admin
update public.profiles set is_admin = true where id = '55555555-5555-5555-5555-555555555555';

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

create function pg_temp.as_user(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
create function pg_temp.as_anon() returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
$$;

-- Signed out: events are kept without a user.
select pg_temp.as_anon();
set local role anon;
insert into checks values ('anon batch keeps known events only',
  public.track_events('aaaaaaaa-0000-0000-0000-00000000000a', '[
    {"name":"feed_viewed","occurredAt":"2026-12-09T10:00:00Z"},
    {"name":"page_saved","properties":{"pageId":"x"}},
    {"name":"not_a_real_event"}
  ]'::jsonb, '0.1.0', '17.5') = 2);
do $$ begin
  perform count(*) from public.analytics_events;
  raise exception 'anon read events';
exception when insufficient_privilege then null;
end $$;
insert into checks values ('anon cannot read events', true);
reset role;
insert into checks values ('anon events have no user',
  (select count(*) from public.analytics_events where install_id = 'aaaaaaaa-0000-0000-0000-00000000000a' and user_id is null) = 2);

-- Signed in: events and crashes carry the user.
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
select public.track_events('bbbbbbbb-0000-0000-0000-00000000000b',
  '[{"name":"feed_viewed"},{"name":"feed_viewed"},{"name":"binder_created"}]'::jsonb);
select public.report_crash('bbbbbbbb-0000-0000-0000-00000000000b', '{"crashDiagnostics":[]}'::jsonb, '0.1.0', '17.5');
do $$ begin
  perform public.product_metrics();
  raise exception 'non-admin read metrics';
exception when insufficient_privilege then null;
end $$;
insert into checks values ('oversized batch rejected', true);
do $$ begin
  perform public.track_events('bbbbbbbb-0000-0000-0000-00000000000b',
    (select jsonb_agg(jsonb_build_object('name', 'feed_viewed')) from generate_series(1, 101)));
  raise exception 'accepted 101 events';
exception when invalid_parameter_value then null;
end $$;
reset role;
insert into checks values ('signed-in events carry the user',
  (select count(*) from public.analytics_events where user_id = '11111111-1111-1111-1111-111111111111') = 3);
insert into checks values ('crash stored',
  (select count(*) from public.crash_reports where user_id = '11111111-1111-1111-1111-111111111111') = 1);

-- Admin metrics: 2 installs viewed the feed, 1 saved.
select pg_temp.as_user('55555555-5555-5555-5555-555555555555');
set local role authenticated;
insert into checks
  select 'admin metrics save rate', (m ->> 'saveRate')::numeric = 0.5 and (m ->> 'installs')::int = 2
     and (m -> 'events' -> 'feed_viewed' ->> 'events')::int = 3 and (m ->> 'crashes')::int = 1
  from public.product_metrics('2000-01-01') m;
reset role;

-- Future timestamps are clamped to now.
select public.track_events('cccccccc-0000-0000-0000-00000000000c', '[{"name":"app_opened","occurredAt":"2099-01-01T00:00:00Z"}]');
insert into checks values ('future times clamped',
  (select occurred_at <= now() from public.analytics_events where install_id = 'cccccccc-0000-0000-0000-00000000000c'));

-- Card scan events (free, on-device scanning) are kept.
insert into checks values ('scan events kept',
  public.track_events('dddddddd-0000-0000-0000-00000000000d',
    '[{"name":"scan_started"},{"name":"scan_matched","properties":{"confident":"true"}},{"name":"scan_added","properties":{"to":"page"}}]') = 3);

-- Account deletion removes the account's telemetry.
delete from auth.users where id = '11111111-1111-1111-1111-111111111111';
insert into checks values ('deletion removes events and crashes',
  (select count(*) from public.analytics_events where install_id = 'bbbbbbbb-0000-0000-0000-00000000000b') = 0
  and (select count(*) from public.crash_reports) = 0);

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
