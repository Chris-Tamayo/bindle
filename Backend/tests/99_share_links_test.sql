-- Share links: owners make and stop links; anyone with a live link sees the
-- binder or page, published or not; nobody else can make, stop or list links,
-- and removed, held or deleted pages never show.
\set ON_ERROR_STOP 1
begin;

insert into auth.users (id) values
  ('11111111-1111-1111-1111-111111111111'),  -- ash: owner
  ('22222222-2222-2222-2222-222222222222');  -- misty: someone else
update public.profiles set username = 'ash' where id = '11111111-1111-1111-1111-111111111111';

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;
create temp table tokens (name text primary key, token text);
grant insert, select on tokens to anon, authenticated;

create function pg_temp.as_user(uid text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;

insert into public.binders (id, owner_id, title, sort_order) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Eeveelutions', 0);
insert into public.pages (id, binder_id, owner_id, title, layout, sort_order) values
  ('bbbbbbbb-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Page one', 'pocket4', 0),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Page two', 'pocket4', 1),
  ('bbbbbbbb-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Held page', 'pocket4', 2);
update public.pages set moderation_status = 'held' where id = 'bbbbbbbb-0000-0000-0000-000000000003';
insert into public.slots (page_id, position, card_snapshot, state)
select 'bbbbbbbb-0000-0000-0000-000000000001', i,
  case when i < 2 then jsonb_build_object('id', 'c' || i, 'name', 'Eevee', 'setName', 'S', 'number', i::text, 'language', 'en') end,
  case i when 0 then 'owned' when 1 then 'wanted' else 'empty' end
from generate_series(0, 3) i;

-- Tokens look right and differ every time.
insert into checks values ('tokens are 16 base62 characters',
  (select bool_and(t ~ '^[A-Za-z0-9]{16}$') from (select public.new_share_token() t from generate_series(1, 50)) x));
insert into checks values ('tokens are unique',
  (select count(distinct t) = 200 from (select public.new_share_token() t from generate_series(1, 200)) x));

-- Owner makes links; asking again returns the same one.
select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
insert into tokens values ('binder', public.create_share_link('binder', 'aaaaaaaa-0000-0000-0000-000000000001'));
insert into tokens values ('page', public.create_share_link('page', 'bbbbbbbb-0000-0000-0000-000000000001'));
insert into checks values ('same link on a second share',
  public.create_share_link('binder', 'aaaaaaaa-0000-0000-0000-000000000001') = (select token from tokens where name = 'binder'));
do $$ begin
  begin perform 1 from public.share_links; raise exception 'read share_links directly';
  exception when insufficient_privilege then null; end;
end $$;
insert into checks values ('nobody reads the table directly', true);
do $$ begin
  begin perform public.create_share_link('page', 'bbbbbbbb-0000-0000-0000-00000000ffff'); raise exception 'shared a missing page';
  exception when sqlstate 'P0001' then null; end;
end $$;
insert into checks values ('unsynced items cannot be shared', true);
reset role;

-- Someone else can't share or stop ash's things.
select pg_temp.as_user('22222222-2222-2222-2222-222222222222');
set local role authenticated;
do $$ begin
  begin perform public.create_share_link('binder', 'aaaaaaaa-0000-0000-0000-000000000001'); raise exception 'shared someone else''s binder';
  exception when sqlstate 'P0001' then null; end;
end $$;
insert into checks values ('others cannot share', true);
select public.stop_sharing('binder', 'aaaaaaaa-0000-0000-0000-000000000001');
insert into checks values ('others cannot stop a link', public.shared_item((select token from tokens where name = 'binder')) is not null);
reset role;

-- Anyone with the link sees it, though nothing is published.
set local role anon;
insert into checks values ('anon sees a private binder by link',
  (select public.shared_item(token)->>'title' from tokens where name = 'binder') = 'Eeveelutions'
  and (select public.shared_item(token)->>'ownerUsername' from tokens where name = 'binder') = 'ash');
insert into checks values ('binder link hides held pages',
  (select jsonb_array_length(public.shared_item(token)->'pages') from tokens where name = 'binder') = 2);
insert into checks values ('binder pages in order',
  (select public.shared_item(token)->'pages'->0->>'title' from tokens where name = 'binder') = 'Page one');
insert into checks values ('page link shows cards and owned count',
  (select (public.shared_item(token)->'pages'->0->>'owned')::int from tokens where name = 'page') = 1
  and (select (public.shared_item(token)->'pages'->0->>'filled')::int from tokens where name = 'page') = 2
  and (select jsonb_array_length(public.shared_item(token)->'pages'->0->'grid'->'slots') from tokens where name = 'page') = 4);
insert into checks values ('unknown token is null', public.shared_item('NoSuchToken12345') is null);
insert into checks values ('sharing does not publish',
  not exists (select 1 from public.public_page_cards where id = 'bbbbbbbb-0000-0000-0000-000000000001'));
do $$ begin
  begin perform public.create_share_link('page', 'bbbbbbbb-0000-0000-0000-000000000001'); raise exception 'anon made a link';
  exception when insufficient_privilege then null; end;
end $$;
insert into checks values ('anon cannot make links', true);
reset role;

-- Removed or deleted pages stop showing; stopping a link kills it for good.
update public.pages set moderation_status = 'removed' where id = 'bbbbbbbb-0000-0000-0000-000000000001';
insert into checks values ('removed page link is null',
  (select public.shared_item(token) from tokens where name = 'page') is null);
update public.pages set moderation_status = 'visible' where id = 'bbbbbbbb-0000-0000-0000-000000000001';

select pg_temp.as_user('11111111-1111-1111-1111-111111111111');
set local role authenticated;
select public.stop_sharing('page', 'bbbbbbbb-0000-0000-0000-000000000001');
insert into checks values ('stopped link is null', (select public.shared_item(token) from tokens where name = 'page') is null);
insert into checks values ('sharing again makes a new link',
  public.create_share_link('page', 'bbbbbbbb-0000-0000-0000-000000000001') <> (select token from tokens where name = 'page'));
select public.delete_synced('binder', 'aaaaaaaa-0000-0000-0000-000000000001');
insert into checks values ('deleted binder link is null', (select public.shared_item(token) from tokens where name = 'binder') is null);
reset role;

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
