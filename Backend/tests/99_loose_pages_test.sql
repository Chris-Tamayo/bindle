-- Pages outside a binder sync, start private, and can be published on their own.
\set ON_ERROR_STOP 1
begin;
insert into auth.users (id) values
  ('88888888-8888-8888-8888-888888888881'), ('88888888-8888-8888-8888-888888888882');
create temp table checks (name text, ok boolean);
grant insert, select on checks to authenticated;

create function pg_temp.page(at text, extra jsonb) returns jsonb language sql as $$
  select jsonb_build_object('id', '88888888-0000-0000-0000-000000000002', 'title', 'Loose page', 'updatedAt', at,
    'grid', '{"layout": "pocket4", "slots": [{"card": {"id": "x", "name": "Snorlax", "setName": "Jungle",
      "number": "11", "language": "en"}, "state": "owned"}]}'::jsonb) || extra
$$;

select set_config('request.jwt.claims', '{"sub": "88888888-8888-8888-8888-888888888881", "role": "authenticated"}', true);
set local role authenticated;
select public.claim_username('loose_pages');
select public.sync_page(pg_temp.page('2026-12-09T10:00:00Z', '{}'));
insert into checks values ('comes back with no binder',
  (select p->'binderId' = 'null'::jsonb and p->>'title' = 'Loose page' and p->'grid'->'slots'->0->>'state' = 'owned'
   from jsonb_array_elements(public.my_changes()->'pages') p));
insert into checks values ('syncing doesn''t publish it', (select visibility = 'private' from public.pages
  where id = '88888888-0000-0000-0000-000000000002'));

-- Someone else can't see it, take it over, or put a page in this binder.
select public.sync_binder('{"id": "88888888-0000-0000-0000-000000000001", "title": "Home",
  "defaultLayout": "pocket4", "sortOrder": 0, "updatedAt": "2026-12-09T10:00:00Z"}'::jsonb);
select set_config('request.jwt.claims', '{"sub": "88888888-8888-8888-8888-888888888882", "role": "authenticated"}', true);
insert into checks values ('others don''t see it', (select count(*) = 0 from public.pages
  where id = '88888888-0000-0000-0000-000000000002'));
do $$ begin
  begin perform public.sync_page(pg_temp.page('2027-12-09T10:00:00Z', '{}')); raise exception 'took over a loose page';
  exception when insufficient_privilege then null; end;
  begin perform public.sync_page(pg_temp.page('2026-12-09T10:00:00Z',
    '{"id": "88888888-0000-0000-0000-000000000003", "binderId": "88888888-0000-0000-0000-000000000001"}'));
    raise exception 'added a page to someone else''s binder';
  exception when insufficient_privilege then null; end;
end $$;

-- Moving it into a binder, and deleting a loose page, both work as for any page.
select set_config('request.jwt.claims', '{"sub": "88888888-8888-8888-8888-888888888881", "role": "authenticated"}', true);
select public.sync_page(pg_temp.page('2026-12-09T11:00:00Z', '{"binderId": "88888888-0000-0000-0000-000000000001"}'));
insert into checks values ('moves into a binder', (select binder_id = '88888888-0000-0000-0000-000000000001' from public.pages
  where id = '88888888-0000-0000-0000-000000000002'));
select public.sync_page(pg_temp.page('2026-12-09T10:00:00Z', '{"id": "88888888-0000-0000-0000-000000000004"}'));
select public.delete_synced('page', '88888888-0000-0000-0000-000000000004', '2026-12-09T12:00:00Z');
insert into checks values ('deletes', (select deleted_at is not null from public.pages
  where id = '88888888-0000-0000-0000-000000000004'));

-- Published on its own: others see it on Discover, like it, save it and copy it.
select public.sync_page(pg_temp.page('2026-12-09T13:00:00Z', '{"id": "88888888-0000-0000-0000-000000000005",
  "grid": {"layout": "pocket4", "slots": [
    {"card": {"id": "a", "name": "A", "setName": "Jungle", "number": "1", "language": "en"}, "state": "owned"},
    {"card": {"id": "b", "name": "B", "setName": "Jungle", "number": "2", "language": "en"}, "state": "wanted"},
    {"card": {"id": "c", "name": "C", "setName": "Jungle", "number": "3", "language": "en"}, "state": "wanted"},
    {"card": {"id": "d", "name": "D", "setName": "Jungle", "number": "4", "language": "en"}, "state": "wanted"}]}}'));
select public.publish_page('88888888-0000-0000-0000-000000000005');
select public.sync_page(pg_temp.page('2026-12-09T14:00:00Z', '{"id": "88888888-0000-0000-0000-000000000005",
  "title": "Renamed", "grid": {"layout": "pocket4", "slots": [
    {"card": {"id": "a", "name": "A", "setName": "Jungle", "number": "1", "language": "en"}, "state": "owned"},
    {"card": {"id": "b", "name": "B", "setName": "Jungle", "number": "2", "language": "en"}, "state": "wanted"},
    {"card": {"id": "c", "name": "C", "setName": "Jungle", "number": "3", "language": "en"}, "state": "wanted"},
    {"card": {"id": "d", "name": "D", "setName": "Jungle", "number": "4", "language": "en"}, "state": "wanted"}]}}'));
-- Their own devices are told, however long ago it was edited. Others aren't.
insert into checks values ('own devices know it is public',
  (public.my_changes('2100-01-01')->'publicPages') = '["88888888-0000-0000-0000-000000000005"]'::jsonb);
select set_config('request.jwt.claims', '{"sub": "88888888-8888-8888-8888-888888888882", "role": "authenticated"}', true);
insert into checks values ('others aren''t told', (public.my_changes()->'publicPages') = '[]'::jsonb);
select public.claim_username('loose_fan');
insert into checks values ('others see it, with no binder', (select binder_id is null and title = 'Renamed'
  from public.public_page_cards where id = '88888888-0000-0000-0000-000000000005'));
insert into checks values ('it is on Discover', exists (select 1 from public.new_pages(50, 0) n
  where to_jsonb(n)::text like '%88888888-0000-0000-0000-000000000005%'));
insert into checks values ('it can be liked',
  (public.like_page('88888888-0000-0000-0000-000000000005', true)->>'likeCount')::integer = 1);
select public.bookmark_page('88888888-0000-0000-0000-000000000005', true);
insert into checks values ('it is in Saved', public.my_saved()::text like '%88888888-0000-0000-0000-000000000005%');
select public.sync_binder('{"id": "88888888-0000-0000-0000-000000000006", "title": "Fan",
  "defaultLayout": "pocket4", "sortOrder": 0, "updatedAt": "2026-12-09T10:00:00Z"}'::jsonb);
insert into checks values ('it can be copied', public.save_page('88888888-0000-0000-0000-000000000005',
  '88888888-0000-0000-0000-000000000007', '88888888-0000-0000-0000-000000000006') is not null);
select set_config('request.jwt.claims', '{"sub": "88888888-8888-8888-8888-888888888881", "role": "authenticated"}', true);
select public.unpublish_page('88888888-0000-0000-0000-000000000005');
insert into checks values ('and made private again', not exists (select 1 from public.public_page_cards
  where id = '88888888-0000-0000-0000-000000000005'));
insert into checks values ('own devices know it is private', (public.my_changes()->'publicPages') = '[]'::jsonb);
reset role;
do $$ declare failed text; begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'failed: %', failed; end if;
end $$;
rollback;
