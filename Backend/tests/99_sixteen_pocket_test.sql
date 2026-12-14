-- 16-pocket (4x4) pages sync, and every pocket count says 16 for them.
\set ON_ERROR_STOP 1
begin;

insert into auth.users (id) values ('11111111-1111-1111-1111-111111111111');

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

insert into checks values ('capacities', public.layout_capacity('pocket4') = 4 and public.layout_capacity('pocket9') = 9
  and public.layout_capacity('pocket12') = 12 and public.layout_capacity('pocket16') = 16
  and public.layout_capacity('pocket25') is null);

select set_config('request.jwt.claims', json_build_object('sub', '11111111-1111-1111-1111-111111111111', 'role', 'authenticated')::text, true);
set local role authenticated;

insert into checks values ('sync 16-pocket binder', public.sync_binder('{
  "id": "aaaaaaaa-0000-0000-0000-000000000016", "title": "Big pages", "defaultLayout": "pocket16",
  "sortOrder": 0, "updatedAt": "2026-12-14T10:00:00Z"}'::jsonb) = 'saved');
insert into checks values ('sync 16-pocket page', public.sync_page('{
  "id": "bbbbbbbb-0000-0000-0000-000000000016", "binderId": "aaaaaaaa-0000-0000-0000-000000000016",
  "title": "Sixteen", "tags": [], "sortOrder": 0, "updatedAt": "2026-12-14T10:00:00Z",
  "grid": {"layout": "pocket16", "slots": [
    {"card": {"id": "base1-1", "name": "C1", "setName": "Base Set", "number": "1", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-2", "name": "C2", "setName": "Base Set", "number": "2", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-3", "name": "C3", "setName": "Base Set", "number": "3", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-4", "name": "C4", "setName": "Base Set", "number": "4", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-5", "name": "C5", "setName": "Base Set", "number": "5", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-6", "name": "C6", "setName": "Base Set", "number": "6", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-7", "name": "C7", "setName": "Base Set", "number": "7", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-8", "name": "C8", "setName": "Base Set", "number": "8", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-9", "name": "C9", "setName": "Base Set", "number": "9", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-10", "name": "C10", "setName": "Base Set", "number": "10", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-11", "name": "C11", "setName": "Base Set", "number": "11", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-12", "name": "C12", "setName": "Base Set", "number": "12", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-13", "name": "C13", "setName": "Base Set", "number": "13", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-14", "name": "C14", "setName": "Base Set", "number": "14", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-15", "name": "C15", "setName": "Base Set", "number": "15", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-16", "name": "C16", "setName": "Base Set", "number": "16", "language": "en"}, "state": "owned"}]}}'::jsonb) = 'saved');
insert into checks values ('sixteen slots written', (select count(*) from public.slots) = 16);
do $$ begin
  begin
    perform public.sync_page('{
      "id": "bbbbbbbb-0000-0000-0000-000000000017", "binderId": "aaaaaaaa-0000-0000-0000-000000000016",
      "title": "Seventeen", "tags": [], "sortOrder": 1, "updatedAt": "2026-12-14T10:00:00Z",
      "grid": {"layout": "pocket16", "slots": [
        {"card": {"id": "base1-1", "name": "C1", "setName": "Base Set", "number": "1", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-2", "name": "C2", "setName": "Base Set", "number": "2", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-3", "name": "C3", "setName": "Base Set", "number": "3", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-4", "name": "C4", "setName": "Base Set", "number": "4", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-5", "name": "C5", "setName": "Base Set", "number": "5", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-6", "name": "C6", "setName": "Base Set", "number": "6", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-7", "name": "C7", "setName": "Base Set", "number": "7", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-8", "name": "C8", "setName": "Base Set", "number": "8", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-9", "name": "C9", "setName": "Base Set", "number": "9", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-10", "name": "C10", "setName": "Base Set", "number": "10", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-11", "name": "C11", "setName": "Base Set", "number": "11", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-12", "name": "C12", "setName": "Base Set", "number": "12", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-13", "name": "C13", "setName": "Base Set", "number": "13", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-14", "name": "C14", "setName": "Base Set", "number": "14", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-15", "name": "C15", "setName": "Base Set", "number": "15", "language": "en"}, "state": "owned"},
    {"card": {"id": "base1-16", "name": "C16", "setName": "Base Set", "number": "16", "language": "en"}, "state": "owned"},
    {"card": null, "state": "empty"}]}}'::jsonb);
    raise exception 'took 17 slots';
  exception when sqlstate 'P0001' then
    if sqlerrm not like 'too many slots%' then raise; end if;
  end;
end $$;
insert into checks values ('a 16-pocket page holds 16 cards at most', true);

reset role;
insert into checks values ('shared page says 16 pockets',
  (select (public.shared_page_json(p)->>'capacity')::integer from public.pages p
   where p.id = 'bbbbbbbb-0000-0000-0000-000000000016') = 16);

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;

rollback;
