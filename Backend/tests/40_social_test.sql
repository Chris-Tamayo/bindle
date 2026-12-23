-- Likes, saves, credit and notifications (PRD Phase 5 acceptance: copied
-- slots start wanted, the creator is credited and notified, self-actions do
-- not inflate counts).
\set ON_ERROR_STOP 1
begin;

insert into auth.users (id) values
  ('11111111-1111-1111-1111-111111111111'),  -- ash: creator
  ('22222222-2222-2222-2222-222222222222'),  -- misty: saver
  ('33333333-3333-3333-3333-333333333333'),  -- brock: saver
  ('44444444-4444-4444-4444-444444444444');  -- gary: blocked by ash
update public.profiles set username = 'ash' where id = '11111111-1111-1111-1111-111111111111';
update public.profiles set username = 'misty' where id = '22222222-2222-2222-2222-222222222222';
update public.profiles set username = 'brock' where id = '33333333-3333-3333-3333-333333333333';
update public.profiles set username = 'gary' where id = '44444444-4444-4444-4444-444444444444';
insert into public.blocks (blocker_id, blocked_id) values
  ('11111111-1111-1111-1111-111111111111', '44444444-4444-4444-4444-444444444444');

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

create function pg_temp.as_user(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;

-- Binders for everyone.
insert into public.binders (id, owner_id, title) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Ash binder'),
  ('aaaaaaaa-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222', 'Misty binder'),
  ('aaaaaaaa-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333', 'Brock binder'),
  ('aaaaaaaa-0000-0000-0000-000000000004', '44444444-4444-4444-4444-444444444444', 'Gary binder');

-- Ash's public page: two owned, one wanted, rest empty.
insert into public.pages (id, binder_id, owner_id, title, layout, tags, visibility, published_at)
values ('bbbbbbbb-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'Legendary beasts', 'pocket9', '{beasts}', 'public', now());
insert into public.slots (page_id, position, card_snapshot, state)
select 'bbbbbbbb-0000-0000-0000-000000000001', i - 1,
       case when i <= 3 then jsonb_build_object('id', 'c' || i, 'name', 'Card ' || i, 'setName', 'S', 'number', i::text, 'language', 'en') end,
       case when i <= 2 then 'owned' when i = 3 then 'wanted' else 'empty' end
from generate_series(1, 9) i;

-- Ash's private page.
insert into public.pages (id, binder_id, owner_id, title, layout)
values ('bbbbbbbb-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111111', 'Secret', 'pocket9');

-- Likes ------------------------------------------------------------------------
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('like returns count',
  (public.like_page('bbbbbbbb-0000-0000-0000-000000000001') ->> 'likeCount')::integer = 1);
insert into checks values ('liking twice counts once',
  (public.like_page('bbbbbbbb-0000-0000-0000-000000000001') ->> 'likeCount')::integer = 1);
insert into checks values ('my_page_state shows like',
  public.my_page_state(array['bbbbbbbb-0000-0000-0000-000000000001'::uuid]) -> 'liked' ? 'bbbbbbbb-0000-0000-0000-000000000001');
do $$ begin
  perform public.like_page('bbbbbbbb-0000-0000-0000-000000000002'); raise exception 'liked a private page';
exception when sqlstate 'P0001' then if sqlerrm <> 'This page isn''t available.' then raise; end if;
end $$;
insert into checks values ('private pages cannot be liked', true);
reset role;

select pg_temp.as_user('33333333-3333-3333-3333-333333333333');
set local role authenticated;
select public.like_page('bbbbbbbb-0000-0000-0000-000000000001');
insert into checks values ('unlike decrements',
  (public.like_page('bbbbbbbb-0000-0000-0000-000000000001', false) ->> 'likeCount')::integer = 1);
select public.like_page('bbbbbbbb-0000-0000-0000-000000000001');
reset role;

select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
do $$ begin
  perform public.like_page('bbbbbbbb-0000-0000-0000-000000000001'); raise exception 'liked own page';
exception when sqlstate 'P0001' then if sqlerrm <> 'You can''t like your own page.' then raise; end if;
end $$;
insert into checks values ('self-like refused', true);
reset role;

select pg_temp.as_user('44444444-4444-4444-4444-444444444444');
set local role authenticated;
do $$ begin
  perform public.like_page('bbbbbbbb-0000-0000-0000-000000000001'); raise exception 'blocked user liked';
exception when sqlstate 'P0001' then if sqlerrm <> 'This page isn''t available.' then raise; end if;
end $$;
insert into checks values ('blocked user cannot like', true);
reset role;

insert into checks values ('like_count is distinct users',
  (select like_count from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000001') = 2);

-- Likes are private. Profile › Liked reads page_likes and public_page_cards
-- straight through the API, so row level security is what keeps others out.
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('you see only your own likes',
  (select count(*) = 1 and bool_and(user_id = auth.uid()) from public.page_likes));
insert into checks values ('a liked page''s card is readable',
  exists (select 1 from public.public_page_cards c join public.page_likes l on l.page_id = c.id));
reset role;
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
insert into checks values ('a creator can''t see who liked their page', not exists (select 1 from public.page_likes));
insert into checks values ('my_page_state doesn''t show others'' likes',
  public.my_page_state(array['bbbbbbbb-0000-0000-0000-000000000001'::uuid]) -> 'liked' = '[]'::jsonb);
reset role;
select set_config('request.jwt.claims', '', true), set_config('request.jwt.claim.sub', '', true);
set local role anon;
do $$ begin
  if exists (select 1 from public.page_likes) then raise exception 'signed-out visitors can read likes'; end if;
exception when insufficient_privilege then null;
end $$;
reset role;
insert into checks values ('signed-out visitors see no likes', true);

-- Clients cannot write likes, saves or counters directly.
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
do $$ begin
  insert into public.page_likes (user_id, page_id)
  values ('22222222-2222-2222-2222-222222222222', 'bbbbbbbb-0000-0000-0000-000000000002');
  raise exception 'direct like insert allowed';
exception when insufficient_privilege then null;
end $$;
do $$ begin
  update public.pages set save_count = 999 where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  raise exception 'counter write allowed';
exception when insufficient_privilege then null;
end $$;
insert into checks values ('no direct writes to likes or counters', true);
reset role;

-- Saves ----------------------------------------------------------------------------
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
create temp table misty_save as
select public.save_page('bbbbbbbb-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000001',
                        'aaaaaaaa-0000-0000-0000-000000000002') as result;
reset role;

insert into checks values ('save counted', (select (result ->> 'counted')::boolean from misty_save));
insert into checks values ('save count returned', (select (result ->> 'saveCount')::integer from misty_save) = 1);
insert into checks values ('copy credits creator',
  (select result -> 'page' ->> 'sourceCreatorUsername' from misty_save) = 'ash'
  and (select source_creator_id from public.pages where id = 'cccccccc-0000-0000-0000-000000000001') = '11111111-1111-1111-1111-111111111111'
  and (select source_page_id from public.pages where id = 'cccccccc-0000-0000-0000-000000000001') = 'bbbbbbbb-0000-0000-0000-000000000001');
insert into checks values ('copied slots start wanted',
  (select count(*) from public.slots where page_id = 'cccccccc-0000-0000-0000-000000000001' and state = 'owned') = 0
  and (select count(*) from public.slots where page_id = 'cccccccc-0000-0000-0000-000000000001' and state = 'wanted') = 3
  and (select count(*) from public.slots where page_id = 'cccccccc-0000-0000-0000-000000000001' and state = 'empty') = 6);
insert into checks values ('copy is private and in chosen binder',
  (select visibility = 'private' and binder_id = 'aaaaaaaa-0000-0000-0000-000000000002' and owner_id = '22222222-2222-2222-2222-222222222222'
   from public.pages where id = 'cccccccc-0000-0000-0000-000000000001'));
insert into checks values ('payload grid has 9 slots',
  (select jsonb_array_length(result -> 'page' -> 'grid' -> 'slots') from misty_save) = 9);
insert into checks values ('creator notified',
  (select count(*) from public.notifications where user_id = '11111111-1111-1111-1111-111111111111' and type = 'page_saved') = 1);

-- Saving again makes another copy but doesn't count again.
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('second save by same user not counted',
  (public.save_page('bbbbbbbb-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000002',
                    'aaaaaaaa-0000-0000-0000-000000000002') ->> 'counted')::boolean = false);
do $$ begin
  perform public.save_page('bbbbbbbb-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000003',
                           'aaaaaaaa-0000-0000-0000-000000000001');
  raise exception 'saved into someone else''s binder';
exception when sqlstate 'P0001' then if sqlerrm <> 'Choose one of your binders.' then raise; end if;
end $$;
insert into checks values ('must save into own binder', true);
reset role;

-- A second saver: counts and folds into the same unread notification.
select pg_temp.as_user('33333333-3333-3333-3333-333333333333');
set local role authenticated;
select public.save_page('bbbbbbbb-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000004',
                        'aaaaaaaa-0000-0000-0000-000000000003');
reset role;
insert into checks values ('save_count is distinct savers',
  (select save_count from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000001') = 2);
insert into checks values ('save notifications aggregate',
  (select count(*) = 1 and max(event_count) = 2 from public.notifications
    where user_id = '11111111-1111-1111-1111-111111111111' and type = 'page_saved'));

-- Self-save is refused; it's a duplicate, not a public save.
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
do $$ begin
  perform public.save_page('bbbbbbbb-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000005',
                           'aaaaaaaa-0000-0000-0000-000000000001');
  raise exception 'saved own page';
exception when sqlstate 'P0001' then if sqlerrm <> 'This is your page. Use Duplicate to copy it.' then raise; end if;
end $$;
insert into checks values ('self-save refused', true);
reset role;

-- Self-copy loop: misty publishes her copy; ash saving it gets a copy, no count.
update public.pages set visibility = 'public', published_at = now() where id = 'cccccccc-0000-0000-0000-000000000001';
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
insert into checks values ('self-copy loop not counted',
  (public.save_page('cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000006',
                    'aaaaaaaa-0000-0000-0000-000000000001') ->> 'counted')::boolean = false);
reset role;
insert into checks values ('self-copy loop leaves counts alone',
  (select save_count from public.pages where id = 'cccccccc-0000-0000-0000-000000000001') = 0
  and (select source_creator_id from public.pages where id = 'cccccccc-0000-0000-0000-000000000006') is null);

-- Copy of a copy credits the original creator.
select pg_temp.as_user('33333333-3333-3333-3333-333333333333');
set local role authenticated;
select public.save_page('cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000007',
                        'aaaaaaaa-0000-0000-0000-000000000003');
reset role;
insert into checks values ('copy of copy credits original creator',
  (select source_creator_id from public.pages where id = 'cccccccc-0000-0000-0000-000000000007') = '11111111-1111-1111-1111-111111111111');

-- Deleting a copy keeps the historical save count (documented rule).
update public.pages set deleted_at = now() where id = 'cccccccc-0000-0000-0000-000000000004';
insert into checks values ('deleting a copy keeps save count',
  (select save_count from public.pages where id = 'bbbbbbbb-0000-0000-0000-000000000001') = 2);

-- Sync carries attribution to the saver's other devices.
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('my_changes includes attribution',
  exists (select 1 from jsonb_array_elements(public.my_changes() -> 'pages') p
          where p ->> 'id' = 'cccccccc-0000-0000-0000-000000000001' and p ->> 'sourceCreatorUsername' = 'ash'));
-- A later sync of the copy keeps attribution.
select public.sync_page(jsonb_build_object(
  'id', 'cccccccc-0000-0000-0000-000000000001', 'binderId', 'aaaaaaaa-0000-0000-0000-000000000002',
  'title', 'My beasts', 'updatedAt', now() + interval '1 minute',
  'grid', jsonb_build_object('layout', 'pocket9', 'slots', '[]'::jsonb)));
reset role;
insert into checks values ('sync keeps attribution',
  (select source_creator_id from public.pages where id = 'cccccccc-0000-0000-0000-000000000001') = '11111111-1111-1111-1111-111111111111');

-- Notifications inbox --------------------------------------------------------------
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
insert into checks values ('inbox shows aggregated save',
  exists (select 1 from jsonb_array_elements(public.my_notifications()) n
          where n ->> 'type' = 'page_saved' and (n ->> 'eventCount')::integer = 2
            and n ->> 'actorUsername' = 'brock' and n ->> 'pageTitle' = 'Legendary beasts'));
select public.mark_notifications_read();
insert into checks values ('mark read',
  not exists (select 1 from jsonb_array_elements(public.my_notifications()) n where n ->> 'readAt' is null));
reset role;
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('inbox is private',
  not exists (select 1 from public.notifications where user_id = '11111111-1111-1111-1111-111111111111'));
reset role;

-- Milestones fire once.
select public.notify_milestone('11111111-1111-1111-1111-111111111111', 'likes_milestone', 'bbbbbbbb-0000-0000-0000-000000000001', 10);
select public.notify_milestone('11111111-1111-1111-1111-111111111111', 'likes_milestone', 'bbbbbbbb-0000-0000-0000-000000000001', 10);
select public.notify_milestone('11111111-1111-1111-1111-111111111111', 'likes_milestone', 'bbbbbbbb-0000-0000-0000-000000000001', 11);
insert into checks values ('milestone once, only at milestones',
  (select count(*) from public.notifications where type = 'likes_milestone') = 1);

-- Leaderboard ------------------------------------------------------------------------
set local role anon;
select set_config('request.jwt.claims', '', true);
insert into checks values ('leaderboard ranks ash first by saves',
  (select public.monthly_leaderboard() -> 'entries' -> 0 ->> 'username') = 'ash'
  and (select (public.monthly_leaderboard() -> 'entries' -> 0 ->> 'saves')::integer) = 2
  and (select public.monthly_leaderboard() -> 'entries' -> 0 ->> 'bestPageTitle') = 'Legendary beasts');
insert into checks values ('last month is empty',
  jsonb_array_length(public.monthly_leaderboard((now() - interval '1 month')::date) -> 'entries') = 0);
reset role;

-- Rate limit.
select pg_temp.as_user('33333333-3333-3333-3333-333333333333');
insert into public.action_log (user_id, action)
select '33333333-3333-3333-3333-333333333333', 'like' from generate_series(1, 300);
set local role authenticated;
do $$ begin
  perform public.like_page('bbbbbbbb-0000-0000-0000-000000000001', false); raise exception 'rate limit not applied';
exception when sqlstate 'P0001' then if sqlerrm not like 'You''re doing that a lot%' then raise; end if;
end $$;
insert into checks values ('likes are rate limited', true);
reset role;

-- Account deletion removes likes and saves with the user.
delete from auth.users where id = '33333333-3333-3333-3333-333333333333';
insert into checks values ('deleted user''s likes gone',
  not exists (select 1 from public.page_likes where user_id = '33333333-3333-3333-3333-333333333333'));

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
