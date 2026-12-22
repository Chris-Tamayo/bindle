-- Master set pages keep their marker through sync and can't be published.
\set ON_ERROR_STOP 1
begin;
insert into auth.users (id) values ('77777777-7777-7777-7777-777777777777');
create temp table checks (name text, ok boolean);
grant insert, select on checks to authenticated;
select set_config('request.jwt.claims',
  '{"sub": "77777777-7777-7777-7777-777777777777", "role": "authenticated"}', true);
set local role authenticated;
select public.claim_username('set_builder');
select public.sync_binder('{"id": "77777777-0000-0000-0000-000000000001", "title": "Jungle master set",
  "defaultLayout": "pocket4", "sortOrder": 0, "updatedAt": "2026-12-09T10:00:00Z"}'::jsonb);

create function pg_temp.page(at text, extra jsonb) returns jsonb language sql as $$
  select jsonb_build_object('id', '77777777-0000-0000-0000-000000000002',
    'binderId', '77777777-0000-0000-0000-000000000001', 'title', 'Jungle 1', 'updatedAt', at,
    'grid', '{"layout": "pocket4", "slots": [{"card": {"id": "x", "name": "Snorlax", "setName": "Jungle",
      "number": "11", "language": "en"}, "state": "wanted"}]}'::jsonb) || extra
$$;

select public.sync_page(pg_temp.page('2026-12-09T10:00:00Z', '{"isSetPage": true}'));
insert into checks values ('marker comes back', (public.my_changes()->'pages'->0->>'isSetPage')::boolean);
select public.sync_page(pg_temp.page('2026-12-09T11:00:00Z', '{}'));
insert into checks values ('an older app keeps the marker', (select is_set_page from public.pages));
do $$ begin
  begin perform public.publish_page('77777777-0000-0000-0000-000000000002'); raise exception 'published a master set page';
  exception when sqlstate 'P0001' then if sqlerrm <> 'Master set pages stay out of Discover.' then raise; end if; end;
end $$;
select public.sync_page(pg_temp.page('2026-12-09T12:00:00Z', '{"isSetPage": false}'));
insert into checks values ('a page moved out is the user''s own', not (select is_set_page from public.pages));
insert into checks values ('and can be published',
  public.publish_page('77777777-0000-0000-0000-000000000002') is not null);
reset role;
do $$ declare failed text; begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'failed: %', failed; end if;
end $$;
rollback;
