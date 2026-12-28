-- The MyBinder account publishes full pages, marked as picks, that stay out of
-- the creator rankings, and nobody else can use its name or its function.
\set ON_ERROR_STOP 1
begin;
create temp table checks (name text, ok boolean);
insert into auth.users (id) values ('99999999-9999-9999-9999-999999999991');

insert into public.card_sets (id, language, tcgdex_id, name)
values ('99999999-0000-0000-0000-000000000001', 'en', 'starter-test', 'Starter test');
insert into public.cards (language, tcgdex_id, set_id, name, number, image_base)
select 'en', 'starter-test-' || n, '99999999-0000-0000-0000-000000000001', 'Horsea ' || n, n::text,
       case when n < 5 then 'https://assets.tcgdex.net/en/x/' || n end
from generate_series(1, 5) n;

create function pg_temp.page(numbers integer[], title text default 'Underwater') returns jsonb language sql as $$
  select jsonb_build_object('id', '99999999-0000-0000-0000-000000000002', 'title', title, 'tags', '["water"]'::jsonb,
    'layout', 'pocket4', 'cards', (select jsonb_agg(jsonb_build_object('language', 'en', 'tcgdexId', 'starter-test-' || n)
      order by i) from unnest(numbers) with ordinality as t(n, i)))
$$;
create function pg_temp.refused(payload jsonb) returns boolean language plpgsql as $$
begin perform public.publish_starter_page(payload); return false; exception when raise_exception then return true; end $$;

insert into checks values ('a gap is refused', pg_temp.refused(pg_temp.page('{1,2,3}')));
insert into checks values ('a card with no picture is refused', pg_temp.refused(pg_temp.page('{1,2,3,5}')));
insert into checks values ('an unknown card is refused', pg_temp.refused(pg_temp.page('{1,2,3,6}')));

select public.publish_starter_page(pg_temp.page('{4,2,3,1}'));
insert into checks values ('published as a full pick with no likes or saves', exists (
  select 1 from public.public_page_cards where id = '99999999-0000-0000-0000-000000000002' and is_seed
    and creator_username = 'mybinder' and filled = 4 and save_count = 0 and like_count = 0
    and grid->'slots'->0->'card'->>'name' = 'Horsea 4' and grid->'slots'->0->'card'->>'setName' = 'Starter test'));

insert into public.page_likes (page_id, user_id)
values ('99999999-0000-0000-0000-000000000002', '99999999-9999-9999-9999-999999999991');
update public.pages set like_count = 1 where id = '99999999-0000-0000-0000-000000000002';
select public.publish_starter_page(pg_temp.page('{1,2,3,4}', 'Under the sea'));
insert into checks values ('publishing again updates it and keeps its likes', (select title = 'Under the sea' and like_count = 1
  and grid->'slots'->0->'card'->>'name' = 'Horsea 1' from public.public_page_cards where id = '99999999-0000-0000-0000-000000000002'));
insert into checks values ('off the leaderboard', public.monthly_leaderboard()::text not like '%mybinder%');
insert into checks values ('off Top pages', not exists (select 1 from public.top_pages('all') where creator_username = 'mybinder'));

insert into checks values ('the name is reserved', public.username_problem('mybinder') is not null
  and public.username_problem('my_binder.team') is not null and public.username_problem('binderfan') is null);
insert into checks select 'lookalike refused: ' || name, public.username_problem(name) = 'That username isn''t allowed.'
from unnest(array['rnybinder', 'myb1nder', 'mybinderr', 'my.b1nd3r', 'mybindr', 'mybincler', 'mibinder', 'mvbinder', 'mybinders', 'mybinder.app']) name;
insert into checks select 'other name allowed: ' || name, public.username_problem(name) is null
from unnest(array['binderfan', 'kamibinder', 'my.binds', 'thebinder', 'ashbinder', 'mybird']) name;
insert into checks values ('only the service role can publish starters',
  not has_function_privilege('authenticated', 'public.publish_starter_page(jsonb)', 'execute')
  and not has_function_privilege('anon', 'public.publish_starter_page(jsonb)', 'execute'));

do $$ declare failed text; begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'failed: %', failed; end if;
end $$;
rollback;
