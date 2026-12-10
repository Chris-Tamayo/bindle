-- Catalog tests. Run after migrations on plain Postgres (see Backend/README.md).
\set ON_ERROR_STOP 1
begin;

create temp table first_ingest as select public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "neo3", "name": "Neo Revelation", "serie": {"name": "Neo"}, "releaseDate": "2001-09-21", "cardCount": {"total": 66, "official": 64}},
  "cards": [
    {"id": "neo3-6", "localId": "6", "name": "Entei", "image": "https://assets.tcgdex.net/en/neo/neo3/6"},
    {"id": "neo3-7", "localId": "7", "name": "Ho-Oh", "image": "https://assets.tcgdex.net/en/neo/neo3/7"},
    {"id": "neo3-bad", "localId": "x"}
  ]}'::jsonb) as upserted;

select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "swsh9", "name": "Brilliant Stars", "releaseDate": "2022-02-25", "cardCount": {"total": 186, "official": 172}},
  "cards": [
    {"id": "swsh9-022", "localId": "022", "name": "Entei V", "image": "https://assets.tcgdex.net/en/swsh/swsh9/022"},
    {"id": "swsh9-TG01", "localId": "TG01", "name": "Flareon"}
  ]}'::jsonb);

select from public.ingest_tcgdex_set('{
  "language": "ja",
  "set": {"id": "SV2a", "name": "ポケモンカード151", "releaseDate": "2023-06-16"},
  "cards": [{"id": "SV2a-025", "localId": "025", "name": "ピカチュウ", "image": "https://assets.tcgdex.net/ja/SV/SV2a/025"}]}'::jsonb);

-- TCG Pocket sets are refused by the database too.
create temp table pocket_ingest as select public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "A4a", "name": "Secluded Springs", "serie": {"id": "tcgp", "name": "Pokémon TCG Pocket"}},
  "cards": [{"id": "A4a-087", "localId": "087", "name": "Entei ex"}]}'::jsonb) as upserted;

-- Re-ingest is idempotent and updates names.
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "neo3", "name": "Neo Revelation", "releaseDate": "2001-09-21"},
  "cards": [{"id": "neo3-6", "localId": "6", "name": "Entei"}]}'::jsonb);

create temp table checks (name text, ok boolean);
grant insert on checks to anon;
insert into checks values
  ('cards without a name are skipped', (select upserted from first_ingest) = 2),
  ('idempotent re-ingest', (select count(*) from public.cards where tcgdex_id = 'neo3-6') = 1),
  ('image kept when re-ingest has none', (select image_base from public.cards where tcgdex_id = 'neo3-6') is not null),
  ('sort number from padded number', (select sort_number from public.cards where tcgdex_id = 'swsh9-022') = 22),
  ('sort number from TG number', (select sort_number from public.cards where tcgdex_id = 'swsh9-TG01') = 1),
  ('runs logged', (select count(*) from public.ingestion_runs) = 4),
  ('pocket set refused', (select upserted from pocket_ingest) = 0
     and not exists (select 1 from public.card_sets where tcgdex_id = 'A4a')
     and not exists (select 1 from public.cards where tcgdex_id = 'A4a-087')),
  ('pocket detection', public.is_digital_only_set('tcgp', null) and public.is_digital_only_set(null, 'Pokémon TCG Pocket')
     and not public.is_digital_only_set('sv', 'Scarlet & Violet') and not public.is_digital_only_set(null, null)),
  ('entei finds both printings, exact name first',
     (select array_agg(tcgdex_id order by ord) from (select tcgdex_id, row_number() over () as ord from public.search_cards('entei')) x)
     = array['neo3-6', 'swsh9-022']),
  ('prefix match ranks above fuzzy', (select tcgdex_id from public.search_cards('entei v') limit 1) = 'swsh9-022'),
  ('typo in multi-word name', exists (select 1 from public.search_cards('entie v') where tcgdex_id = 'swsh9-022')),
  ('punctuation forgiving', exists (select 1 from public.search_cards('hooh') where tcgdex_id = 'neo3-7')),
  ('typo tolerant', exists (select 1 from public.search_cards('entie') where name = 'Entei')),
  ('set name and number match', exists (select 1 from public.search_cards('brilliant 022') where tcgdex_id = 'swsh9-022')),
  ('language filter', not exists (select 1 from public.search_cards('', 'ja') where language <> 'ja')),
  ('japanese name search', exists (select 1 from public.search_cards('ピカチュウ', 'ja'))),
  ('set filter', (select count(*) from public.search_cards('', null, (select id from public.card_sets where tcgdex_id = 'swsh9'))) = 2),
  ('page size capped', (select count(*) from public.search_cards('', null, null, 1000)) <= 100),
  ('no match is empty', not exists (select 1 from public.search_cards('zzzzqqq'))),
  ('sets listed newest first', (select tcgdex_id from public.list_card_sets('en') limit 1) = 'swsh9');

-- Anonymous clients can read but not write.
set local role anon;
insert into checks values ('anon can search', exists (select 1 from public.search_cards('entei')));
reset role;

do $$
begin
  set local role anon;
  begin
    perform public.ingest_tcgdex_set('{"language":"en","set":{"id":"x","name":"x"}}'::jsonb);
    raise exception 'anon was able to ingest';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.cards (language, tcgdex_id, set_id, name, number)
    values ('en', 'evil', (select id from public.card_sets limit 1), 'Evil', '1');
    raise exception 'anon was able to insert a card';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
insert into checks values ('anon cannot write', true);

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;

rollback;
