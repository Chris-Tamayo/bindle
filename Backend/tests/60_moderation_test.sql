-- Moderation (PRD Phase 7 acceptance: reports can hide content; reviewers
-- can act; blocked users disappear; suspended users can't act).
\set ON_ERROR_STOP 1
begin;

insert into auth.users (id) values
  ('11111111-1111-1111-1111-111111111111'),  -- ash: creator
  ('22222222-2222-2222-2222-222222222222'),  -- misty
  ('33333333-3333-3333-3333-333333333333'),  -- brock
  ('44444444-4444-4444-4444-444444444444'),  -- gary
  ('55555555-5555-5555-5555-555555555555');  -- oak: moderator
update public.profiles p set username = u.name
from (values ('11111111-1111-1111-1111-111111111111'::uuid, 'ash'), ('22222222-2222-2222-2222-222222222222'::uuid, 'misty'),
             ('33333333-3333-3333-3333-333333333333'::uuid, 'brock'), ('44444444-4444-4444-4444-444444444444'::uuid, 'gary'),
             ('55555555-5555-5555-5555-555555555555'::uuid, 'oak')) u(id, name)
where p.id = u.id;
update public.profiles set is_admin = true where id = '55555555-5555-5555-5555-555555555555';

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

create function pg_temp.as_user(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;

insert into public.binders (id, owner_id, title) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'A');
insert into public.pages (id, binder_id, owner_id, title, layout, visibility, published_at) values
  ('bbbbbbbb-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111',
   'Beasts', 'pocket9', 'public', now());
insert into public.slots (page_id, position, card_snapshot, state) values
  ('bbbbbbbb-0000-0000-0000-000000000001', 0, '{"id":"c1","name":"Entei","setName":"S","number":"1","language":"en"}', 'owned');

-- Clients can't make themselves moderators.
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
do $$ begin
  update public.profiles set is_admin = true where id = auth.uid(); raise exception 'self-promoted to admin';
exception when insufficient_privilege then null;
end $$;
do $$ begin
  perform public.moderation_queue(); raise exception 'non-admin read the queue';
exception when insufficient_privilege then null;
end $$;
insert into checks values ('moderation is admin only', true);

-- Reports: one open report per reporter, two reporters don't hide yet.
select public.report_content('page', 'bbbbbbbb-0000-0000-0000-000000000001', 'spam', 'same page posted 10 times');
select public.report_content('page', 'bbbbbbbb-0000-0000-0000-000000000001', 'spam');
reset role;
select pg_temp.as_user('33333333-3333-3333-3333-333333333333');
set local role authenticated;
select public.report_content('page', 'bbbbbbbb-0000-0000-0000-000000000001', 'inappropriate');
reset role;
insert into checks values ('duplicate reports collapse',
  (select report_count from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000001') = 2);
insert into checks values ('two reports keep page visible',
  (select moderation_status from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000001') = 'visible');

-- Third distinct reporter holds the page; it leaves discovery.
select pg_temp.as_user('44444444-4444-4444-4444-444444444444');
set local role authenticated;
select public.report_content('page', 'bbbbbbbb-0000-0000-0000-000000000001', 'copyright');
insert into checks values ('held page hidden from others',
  not exists (select 1 from public.pages_with_card(species => 'entei')));
do $$ begin
  perform public.report_content('user', '44444444-4444-4444-4444-444444444444', 'spam'); raise exception 'self report';
exception when sqlstate 'P0001' then if sqlerrm <> 'You can''t report yourself.' then raise; end if;
end $$;
select public.report_content('user', '11111111-1111-1111-1111-111111111111', 'impersonation', 'pretends to be staff');
reset role;
insert into checks values ('three reporters hold the page',
  (select moderation_status from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000001') = 'held');

-- Queue shows held page first with its reasons.
select pg_temp.as_user('55555555-5555-5555-5555-555555555555');
set local role authenticated;
create temp table queue as select public.moderation_queue() as q;
insert into checks values ('queue lists held page first',
  (select q -> 0 ->> 'targetType' from queue) = 'page'
  and (select (q -> 0 ->> 'reportCount')::integer from queue) = 3
  and (select (q -> 0 ->> 'isHeld')::boolean from queue)
  and (select q -> 0 -> 'reasons' ? 'copyright' from queue)
  and (select q -> 0 -> 'details' ->> 0 from queue) = 'same page posted 10 times'
  and (select q -> 1 ->> 'ownerUsername' from queue) = 'ash');

-- Restore dismisses reports and shows the page again.
select public.moderate_page('bbbbbbbb-0000-0000-0000-000000000001', 'restore', 'fine');
reset role;
insert into checks values ('restore makes page visible and dismisses reports',
  (select moderation_status = 'visible' and report_count = 0 from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000001')
  and not exists (select 1 from public.reports where target_type = 'page' and status = 'open'));

-- Remove hides it for good, tells the owner, and blocks republishing.
select pg_temp.as_user('55555555-5555-5555-5555-555555555555');
set local role authenticated;
select public.moderate_page('bbbbbbbb-0000-0000-0000-000000000001', 'remove', 'Proxies aren''t allowed.');
reset role;
insert into checks values ('removed page is private and removed',
  (select moderation_status = 'removed' and visibility = 'private' from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000001'));
insert into checks values ('owner notified of removal',
  exists (select 1 from public.notifications where user_id = '11111111-1111-1111-1111-111111111111'
          and type = 'moderation' and body like '%Proxies aren''t allowed.%'));
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
do $$ begin
  perform public.publish_page('bbbbbbbb-0000-0000-0000-000000000001'); raise exception 'republished removed page';
exception when sqlstate 'P0001' then if sqlerrm not like 'This page was removed%' then raise; end if;
end $$;
reset role;
insert into checks values ('removed page cannot be republished', true);

-- Profanity in a title blocks publishing; Pokémon names in titles are fine.
insert into public.pages (id, binder_id, owner_id, title, layout, tags) values
  ('bbbbbbbb-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'shit page', 'pocket9', '{}'),
  ('bbbbbbbb-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Pokemon 151 favorites', 'pocket9', '{official}');
insert into public.slots (page_id, position, card_snapshot, state)
select p, 0, '{"id":"c1","name":"Entei","setName":"S","number":"1","language":"en"}', 'owned'
from unnest(array['bbbbbbbb-0000-0000-0000-000000000002'::uuid, 'bbbbbbbb-0000-0000-0000-000000000003'::uuid]) p;
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
do $$ begin
  perform public.publish_page('bbbbbbbb-0000-0000-0000-000000000002'); raise exception 'published profanity';
exception when sqlstate 'P0001' then if sqlerrm not like 'Please remove language%' then raise; end if;
end $$;
select public.publish_page('bbbbbbbb-0000-0000-0000-000000000003');
reset role;
insert into checks values ('profanity blocked, normal titles allowed',
  (select visibility from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000003') = 'public');

-- Blocking hides the creator for the blocker only.
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
select public.block_user('11111111-1111-1111-1111-111111111111');
insert into checks values ('blocked creator hidden',
  not exists (select 1 from public.public_page_cards where creator_id = '11111111-1111-1111-1111-111111111111'));
insert into checks values ('my_blocks lists username',
  (select public.my_blocks() -> 0 ->> 'username') = 'ash');
select public.unblock_user('11111111-1111-1111-1111-111111111111');
insert into checks values ('unblock shows them again',
  exists (select 1 from public.public_page_cards where creator_id = '11111111-1111-1111-1111-111111111111'));
reset role;

-- Suspension: pages held, actions refused, lifted with 0 days.
select pg_temp.as_user('55555555-5555-5555-5555-555555555555');
set local role authenticated;
select public.suspend_user('11111111-1111-1111-1111-111111111111', 7, 'Repeated spam.');
reset role;
insert into checks values ('suspension holds public pages',
  (select moderation_status from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000003') = 'held');
insert into checks values ('user report actioned',
  not exists (select 1 from public.reports where status = 'open'));
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
do $$ begin
  perform public.report_content('user', '22222222-2222-2222-2222-222222222222', 'spam'); raise exception 'suspended user acted';
exception when sqlstate 'P0001' then if sqlerrm not like 'Your account is suspended%' then raise; end if;
end $$;
do $$ begin
  perform public.publish_page('bbbbbbbb-0000-0000-0000-000000000003'); raise exception 'suspended user published';
exception when sqlstate 'P0001' then if sqlerrm not like 'Your account is suspended%' then raise; end if;
end $$;
reset role;
insert into checks values ('suspended users cannot act', true);
select pg_temp.as_user('55555555-5555-5555-5555-555555555555');
set local role authenticated;
select public.suspend_user('11111111-1111-1111-1111-111111111111', 0);
reset role;
insert into checks values ('lifting suspension restores pages',
  (select moderation_status from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000003') = 'visible'
  and (select suspended_until from public.profiles where id = '11111111-1111-1111-1111-111111111111') is null);

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
