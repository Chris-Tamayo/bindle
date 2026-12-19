-- Saved pages and binders: Save is an undoable bookmark, save_count counts
-- distinct savers or copiers, public binders are those with a public page,
-- and Saved hides what's no longer public or is blocked.
\set ON_ERROR_STOP 1
begin;

insert into auth.users (id) values
  ('51111111-1111-1111-1111-111111111111'),  -- ash: creator
  ('52222222-2222-2222-2222-222222222222'),  -- misty: saver
  ('53333333-3333-3333-3333-333333333333'),  -- brock: saver and copier
  ('54444444-4444-4444-4444-444444444444');  -- gary: blocked by ash
update public.profiles set username = 'sash' where id = '51111111-1111-1111-1111-111111111111';
update public.profiles set username = 'smisty' where id = '52222222-2222-2222-2222-222222222222';
update public.profiles set username = 'sbrock' where id = '53333333-3333-3333-3333-333333333333';
update public.profiles set username = 'sgary' where id = '54444444-4444-4444-4444-444444444444';
insert into public.blocks (blocker_id, blocked_id) values
  ('51111111-1111-1111-1111-111111111111', '54444444-4444-4444-4444-444444444444');

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

create function pg_temp.as_user(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;

insert into public.binders (id, owner_id, title, sort_order) values
  ('5aaaaaaa-0000-0000-0000-000000000001', '51111111-1111-1111-1111-111111111111', 'Kanto', 0),
  ('5aaaaaaa-0000-0000-0000-000000000002', '51111111-1111-1111-1111-111111111111', 'Private stuff', 1),
  ('5aaaaaaa-0000-0000-0000-000000000003', '53333333-3333-3333-3333-333333333333', 'Brock binder', 0);

-- Kanto: two public pages and one private. Private stuff: private only.
insert into public.pages (id, binder_id, owner_id, title, layout, visibility, published_at, sort_order) values
  ('5bbbbbbb-0000-0000-0000-000000000001', '5aaaaaaa-0000-0000-0000-000000000001',
   '51111111-1111-1111-1111-111111111111', 'Starters', 'pocket9', 'public', now() - interval '1 day', 1),
  ('5bbbbbbb-0000-0000-0000-000000000002', '5aaaaaaa-0000-0000-0000-000000000001',
   '51111111-1111-1111-1111-111111111111', 'Birds', 'pocket9', 'public', now(), 0),
  ('5bbbbbbb-0000-0000-0000-000000000003', '5aaaaaaa-0000-0000-0000-000000000001',
   '51111111-1111-1111-1111-111111111111', 'Draft', 'pocket9', 'private', null, 2),
  ('5bbbbbbb-0000-0000-0000-000000000004', '5aaaaaaa-0000-0000-0000-000000000002',
   '51111111-1111-1111-1111-111111111111', 'Hidden', 'pocket9', 'private', null, 0);
insert into public.slots (page_id, position, card_snapshot, state)
select p, i - 1,
       case when i <= 2 then jsonb_build_object('id', 'c' || i, 'name', 'Card ' || i, 'setName', 'S', 'number', i::text, 'language', 'en') end,
       case when i <= 2 then 'owned' else 'empty' end
from unnest(array['5bbbbbbb-0000-0000-0000-000000000001', '5bbbbbbb-0000-0000-0000-000000000002',
                  '5bbbbbbb-0000-0000-0000-000000000003', '5bbbbbbb-0000-0000-0000-000000000004']::uuid[]) p,
     generate_series(1, 9) i;

-- Public binders --------------------------------------------------------------
set local role anon;
insert into checks values ('public pages carry their binder',
  (select binder_id from public.public_page_cards where id = '5bbbbbbb-0000-0000-0000-000000000001') = '5aaaaaaa-0000-0000-0000-000000000001');
insert into checks values ('a binder with a public page is public',
  (public.public_binder('5aaaaaaa-0000-0000-0000-000000000001') ->> 'title') = 'Kanto');
insert into checks values ('public binder lists only public pages, in binder order',
  (select array_agg(p ->> 'title' order by o) from jsonb_array_elements(
     public.public_binder('5aaaaaaa-0000-0000-0000-000000000001') -> 'pages') with ordinality as x(p, o))
  = array['Birds', 'Starters']);
insert into checks values ('public binder counts public pages',
  (public.public_binder('5aaaaaaa-0000-0000-0000-000000000001') ->> 'pageCount')::int = 2);
insert into checks values ('public binder has a cover',
  public.public_binder('5aaaaaaa-0000-0000-0000-000000000001') -> 'cover' ->> 'layout' = 'pocket9');
insert into checks values ('a binder with only private pages is not public',
  public.public_binder('5aaaaaaa-0000-0000-0000-000000000002') is null);
insert into checks values ('creator binders lists only public binders',
  jsonb_array_length(public.creator_binders('51111111-1111-1111-1111-111111111111')) = 1);
insert into checks values ('pages in a public binder parse as public pages',
  public.public_binder('5aaaaaaa-0000-0000-0000-000000000001') -> 'pages' -> 0 ? 'creator_username'
  and public.public_binder('5aaaaaaa-0000-0000-0000-000000000001') -> 'pages' -> 0 ? 'binder_id');
do $$ begin
  perform public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000001'); raise exception 'anon saved';
exception when insufficient_privilege then null;
end $$;
insert into checks values ('signed-out users cannot save', true);
reset role;

-- Saving pages ---------------------------------------------------------------
select pg_temp.as_user('52222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('save returns count',
  (public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000001') ->> 'saveCount')::int = 1);
insert into checks values ('saving twice counts once',
  (public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000001') ->> 'saveCount')::int = 1);
insert into checks values ('my_page_state shows bookmark',
  public.my_page_state(array['5bbbbbbb-0000-0000-0000-000000000001'::uuid]) -> 'bookmarked' ? '5bbbbbbb-0000-0000-0000-000000000001'
  and jsonb_array_length(public.my_page_state(array['5bbbbbbb-0000-0000-0000-000000000001'::uuid]) -> 'saved') = 0);
insert into checks values ('saved page is in Saved',
  public.my_saved() -> 'pages' -> 0 ->> 'title' = 'Starters');
do $$ begin
  perform public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000003'); raise exception 'saved a private page';
exception when sqlstate 'P0001' then if sqlerrm <> 'This page isn''t available.' then raise; end if;
end $$;
insert into checks values ('private pages cannot be saved', true);
do $$ begin
  insert into public.page_bookmarks (user_id, page_id)
  values ('52222222-2222-2222-2222-222222222222', '5bbbbbbb-0000-0000-0000-000000000002');
  raise exception 'direct bookmark insert allowed';
exception when insufficient_privilege then null;
end $$;
insert into checks values ('no direct writes to bookmarks', true);
reset role;

select pg_temp.as_user('51111111-1111-1111-1111-111111111111');
set local role authenticated;
do $$ begin
  perform public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000001'); raise exception 'saved own page';
exception when sqlstate 'P0001' then if sqlerrm <> 'This is your page.' then raise; end if;
end $$;
insert into checks values ('own page cannot be saved', true);
do $$ begin
  perform public.bookmark_binder('5aaaaaaa-0000-0000-0000-000000000001'); raise exception 'saved own binder';
exception when sqlstate 'P0001' then if sqlerrm <> 'This is your binder.' then raise; end if;
end $$;
insert into checks values ('own binder cannot be saved', true);
insert into checks values ('others cannot read my bookmarks',
  not exists (select 1 from public.page_bookmarks));
reset role;

select pg_temp.as_user('54444444-4444-4444-4444-444444444444');
set local role authenticated;
do $$ begin
  perform public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000001'); raise exception 'blocked user saved';
exception when sqlstate 'P0001' then if sqlerrm <> 'This page isn''t available.' then raise; end if;
end $$;
insert into checks values ('blocked user cannot save', true);
insert into checks values ('blocked user cannot see binder',
  public.public_binder('5aaaaaaa-0000-0000-0000-000000000001') is null);
reset role;

-- Brock saves and copies: still one saver. Unsaving keeps the copy's count.
select pg_temp.as_user('53333333-3333-3333-3333-333333333333');
set local role authenticated;
insert into checks values ('second saver counts',
  (public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000001') ->> 'saveCount')::int = 2);
insert into checks values ('copying after saving is the same saver',
  (public.save_page('5bbbbbbb-0000-0000-0000-000000000001', '5ccccccc-0000-0000-0000-000000000001',
                    '5aaaaaaa-0000-0000-0000-000000000003') ->> 'saveCount')::int = 2);
insert into checks values ('unsaving keeps a copier counted',
  (public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000001', false) ->> 'saveCount')::int = 2);
reset role;

select pg_temp.as_user('52222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('unsaving lowers the count',
  (public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000001', false) ->> 'saveCount')::int = 1);
insert into checks values ('unsaved page leaves Saved',
  jsonb_array_length(public.my_saved() -> 'pages') = 0);
select public.bookmark_page('5bbbbbbb-0000-0000-0000-000000000001');
reset role;

insert into checks values ('save_count is distinct savers or copiers',
  (select save_count from public.pages where id = '5bbbbbbb-0000-0000-0000-000000000001') = 2);
insert into checks values ('top pages counts saves and copies once per person',
  (select period_saves from public.top_pages('week') where id = '5bbbbbbb-0000-0000-0000-000000000001') = 2);
insert into checks values ('leaderboard counts saves',
  (select (e ->> 'saves')::int from jsonb_array_elements(public.monthly_leaderboard() -> 'entries') e
    where e ->> 'username' = 'sash') = 2);

-- Saving binders ----------------------------------------------------------------
select pg_temp.as_user('52222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('save binder',
  (public.bookmark_binder('5aaaaaaa-0000-0000-0000-000000000001') ->> 'saved')::boolean);
insert into checks values ('public binder shows it saved',
  (public.public_binder('5aaaaaaa-0000-0000-0000-000000000001') ->> 'saved')::boolean);
insert into checks values ('saved binder is in Saved',
  public.my_saved() -> 'binders' -> 0 ->> 'title' = 'Kanto');
do $$ begin
  perform public.bookmark_binder('5aaaaaaa-0000-0000-0000-000000000002'); raise exception 'saved a private binder';
exception when sqlstate 'P0001' then if sqlerrm <> 'This binder isn''t available.' then raise; end if;
end $$;
insert into checks values ('private binders cannot be saved', true);
reset role;

-- Unpublishing hides saved items without dropping the bookmark.
update public.pages set visibility = 'private' where binder_id = '5aaaaaaa-0000-0000-0000-000000000001';
select pg_temp.as_user('52222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('private pages and binders leave Saved',
  jsonb_array_length(public.my_saved() -> 'pages') = 0 and jsonb_array_length(public.my_saved() -> 'binders') = 0);
insert into checks values ('unsave works after unpublish',
  not (public.bookmark_binder('5aaaaaaa-0000-0000-0000-000000000001', false) ->> 'saved')::boolean);
reset role;
update public.pages set visibility = 'public' where id = '5bbbbbbb-0000-0000-0000-000000000001';
select pg_temp.as_user('52222222-2222-2222-2222-222222222222');
set local role authenticated;
insert into checks values ('republished page comes back to Saved',
  jsonb_array_length(public.my_saved() -> 'pages') = 1);
reset role;

-- Account deletion removes bookmarks with the user.
delete from auth.users where id = '52222222-2222-2222-2222-222222222222';
insert into checks values ('deleted user''s saves gone',
  not exists (select 1 from public.page_bookmarks where user_id = '52222222-2222-2222-2222-222222222222'));

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
