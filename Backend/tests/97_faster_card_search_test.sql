-- Index-backed card search: search_text stays current and search still finds
-- cards by name, set name and number.
\set ON_ERROR_STOP 1
begin;

select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "fs1", "name": "Quick Search Set", "releaseDate": "2024-01-01"},
  "cards": [
    {"id": "fs1-001", "localId": "001", "name": "Sprigatito"},
    {"id": "fs1-002", "localId": "002", "name": "Floragato ex"}
  ]}'::jsonb);

create temp table checks (name text, ok boolean);
insert into checks values
  ('search text filled on insert',
     (select search_text from public.cards where tcgdex_id = 'fs1-001') = 'sprigatito quick search set 001'),
  ('every card has search text', not exists (select 1 from public.cards where search_text is null)),
  ('name prefix', exists (select 1 from public.search_cards('sprig') where tcgdex_id = 'fs1-001')),
  ('set name and number', exists (select 1 from public.search_cards('quick 002') where tcgdex_id = 'fs1-002')),
  ('typo still found', exists (select 1 from public.search_cards('sprigatitto') where tcgdex_id = 'fs1-001'));

update public.card_sets set name = 'Renamed Expansion' where tcgdex_id = 'fs1';
update public.cards set name = 'Fuecoco' where tcgdex_id = 'fs1-002';

insert into checks values
  ('set rename updates its cards',
     (select search_text from public.cards where tcgdex_id = 'fs1-001') = 'sprigatito renamed expansion 001'),
  ('found by new set name', exists (select 1 from public.search_cards('renamed 001') where tcgdex_id = 'fs1-001')),
  ('card rename updates search text', exists (select 1 from public.search_cards('fuecoco renamed') where tcgdex_id = 'fs1-002')),
  ('old set name gone', not exists (select 1 from public.search_cards('quick search 001') where tcgdex_id = 'fs1-001'));

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;

rollback;
