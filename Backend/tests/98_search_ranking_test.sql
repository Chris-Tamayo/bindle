-- Search ranking: cards matching every word (name, set or number) rank above
-- name-only near misses, and typos still work when word matches are few.
\set ON_ERROR_STOP 1
begin;

select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "rk-base", "name": "Rank Base Set", "releaseDate": "1999-01-09"},
  "cards": [{"id": "rk-base-58", "localId": "58", "name": "Pikachu"}]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "rk-new", "name": "Rank Newer Expansion", "releaseDate": "2024-05-01"},
  "cards": [
    {"id": "rk-new-1", "localId": "1", "name": "Pikachu Blue Border"},
    {"id": "rk-new-2", "localId": "2", "name": "Pikachu"},
    {"id": "rk-new-3", "localId": "3", "name": "Pikachu ex"},
    {"id": "rk-new-4", "localId": "4", "name": "Dark Pikachu"}]}'::jsonb);

create temp table checks (name text, ok boolean);
insert into checks values
  ('set name word puts that set first',
     (select tcgdex_id from public.search_cards('pikachu rank base') limit 1) = 'rk-base-58'),
  ('exact name, then name prefix, then name word, newest first',
     (select array_agg(tcgdex_id order by ord) from
        (select tcgdex_id, row_number() over () as ord from public.search_cards('pikachu', 'en')
         where tcgdex_id like 'rk-%') x)
     = array['rk-new-2', 'rk-base-58', 'rk-new-1', 'rk-new-3', 'rk-new-4']),
  ('typo found when word matches are few',
     exists (select 1 from public.search_cards('pikachuu rank') where tcgdex_id like 'rk-%')),
  ('paging past the word matches reaches fuzzy ones',
     (select count(*) from public.search_cards('pikachu', 'en', null, 2, 0)) = 2),
  ('empty query browses a set in order',
     (select array_agg(tcgdex_id order by ord) from
        (select tcgdex_id, row_number() over () as ord
         from public.search_cards('', null, (select id from public.card_sets where tcgdex_id = 'rk-new'))) x)
     = array['rk-new-1', 'rk-new-2', 'rk-new-3', 'rk-new-4']);

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;

rollback;
