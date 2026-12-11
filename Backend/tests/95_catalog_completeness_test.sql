-- Catalog completeness tests (20261219000000_catalog_completeness.sql):
-- numberless Japanese cards, exact-link pictures, twin pictures, spelling
-- rules and hand-kept links, English extras, coverage and catalog health.
\set ON_ERROR_STOP 1
begin;

-- Japanese Jungle: no printed numbers, set order from the payload.
create temp table jungle as select public.ingest_tcgplayer_set('{
  "language": "ja",
  "set": {"id": "tcgplayer-23722", "name": "Pokemon Jungle", "serie": {"name": "Original"}, "cardCount": {"total": 4}},
  "cards": [
    {"id": "tcgplayer-576620", "localId": "", "name": "Weedle", "sortOrder": 3, "image": "https://tcgplayer-cdn.tcgplayer.com/product/576620", "tcgplayerId": 576620},
    {"id": "tcgplayer-576610", "localId": "", "name": "Bellsprout", "sortOrder": 1, "image": "https://tcgplayer-cdn.tcgplayer.com/product/576610", "tcgplayerId": 576610},
    {"id": "tcgplayer-576611", "localId": "", "name": "Bellsprout (Holo)", "sortOrder": 2, "tcgplayerId": 576611},
    {"id": "tcgplayer-576630", "localId": "", "name": "Potion", "sortOrder": 4, "tcgplayerId": 576630}
  ]}'::jsonb) as n;

-- Promos printed "M-P" arrive numbered apart ("M-P 1", "M-P 2").
select from public.ingest_tcgplayer_set('{
  "language": "ja",
  "set": {"id": "tcgplayer-24423", "name": "Japanese Promos M-P"},
  "cards": [
    {"id": "tcgplayer-700010", "localId": "M-P 1", "name": "Victory Symbol [1st Place]", "tcgplayerId": 700010},
    {"id": "tcgplayer-700020", "localId": "M-P 2", "name": "Victory Symbol [2nd Place]", "tcgplayerId": 700020}
  ]}'::jsonb);

-- English sets as TCGdex lists them.
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "xy4", "name": "Phantom Forces", "releaseDate": "2014-11-05", "cardCount": {"total": 124, "official": 119}},
  "cards": [
    {"id": "xy4-24a", "localId": "24a", "name": "M Manectric EX"},
    {"id": "xy4-65a", "localId": "65a", "name": "Aegislash EX"},
    {"id": "xy4-1", "localId": "1", "name": "Pinsir"}
  ]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "ex13", "name": "Holon Phantoms", "releaseDate": "2006-05-03", "cardCount": {"total": 111, "official": 110}},
  "cards": [
    {"id": "ex13-102", "localId": "102", "name": "Gyarados ☆ δ"},
    {"id": "ex13-98", "localId": "98", "name": "δ Rainbow Energy"},
    {"id": "ex13-56", "localId": "56", "name": "Nidoran♀ δ"}
  ]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "sm6", "name": "Forbidden Light", "releaseDate": "2018-05-04", "cardCount": {"total": 146, "official": 131}},
  "cards": [
    {"id": "sm6-118", "localId": "118", "name": "Unit Energy FightingDarknessFairy"},
    {"id": "sm6-146", "localId": "146", "name": "Unit Energy FightingDarknessFairy"},
    {"id": "sm6-1", "localId": "1", "name": "Caterpie"}
  ]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "xy12", "name": "Evolutions", "releaseDate": "2016-11-02", "cardCount": {"total": 113, "official": 108}},
  "cards": [{"id": "xy12-109", "localId": "109", "name": "ナッシー[Exeggutor]"}]}'::jsonb);
-- A card TCGdex links to its TCGplayer product, but without a picture.
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "cel25c", "name": "Celebrations: Classic Collection", "releaseDate": "2021-10-08", "cardCount": {"total": 25, "official": 25}},
  "cards": [{"id": "cel25c-4_A", "localId": "4", "name": "Charizard"}]}'::jsonb);
select from public.ingest_card_prices('{"language": "en", "set": "cel25c", "cards": [
  {"tcgdexId": "cel25c-4_A", "tcgplayerIds": {"holo": 250311}, "prices": []}]}'::jsonb);

-- English sets TCGdex counts but barely lists.
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "jumbo", "name": "Jumbo cards", "cardCount": {"total": 160}},
  "cards": []}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "mfb", "name": "My First Battle", "releaseDate": "2023-09-01", "cardCount": {"total": 48}},
  "cards": [
    {"id": "mfb-1", "localId": "1", "name": "Bulbasaur"},
    {"id": "mfb-2", "localId": "2", "name": "Grass Energy"}
  ]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "tk-sm-l", "name": "SM Trainer Kit (Lycanroc)", "cardCount": {"total": 30}},
  "cards": [{"id": "tk-sm-l-1", "localId": "1", "name": "Rockruff"}]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "tk-sm-r", "name": "SM Trainer Kit (Alolan Raichu)", "cardCount": {"total": 30}},
  "cards": [{"id": "tk-sm-r-2", "localId": "2", "name": "Pikachu"}]}'::jsonb);

-- Exact links first, from a regular set group.
create temp table exact_fill as select public.fill_card_images('{
  "group": 2867,
  "products": [{"productId": 250311, "name": "Charizard (Classic Collection)", "number": "4", "image": "https://tcgplayer-cdn.tcgplayer.com/product/250311"}]}'::jsonb) as n;

-- A group spanning many sets: Alternate Art Promos ("065a/119").
create temp table alt_art as select public.fill_card_images('{
  "group": 1451,
  "products": [
    {"productId": 148340, "name": "Aegislash EX", "number": "065a", "image": "https://tcgplayer-cdn.tcgplayer.com/product/148340"},
    {"productId": 131696, "name": "M Manectric EX", "number": "024a", "image": "https://tcgplayer-cdn.tcgplayer.com/product/131696"}
  ]}'::jsonb) as n;

-- Spellings: ☆ = Star, δ dropped or "Delta", ♀ = F, Unit Energy letter codes.
create temp table spelled as select public.fill_card_images('{
  "group": 1400,
  "products": [
    {"productId": 86003, "name": "Gyarados Star (Delta Species)", "number": "102", "image": "https://tcgplayer-cdn.tcgplayer.com/product/86003"},
    {"productId": 84754, "name": "Delta Rainbow Energy", "number": "98", "image": "https://tcgplayer-cdn.tcgplayer.com/product/84754"},
    {"productId": 87722, "name": "Nidoran F (Delta Species)", "number": "56"}
  ]}'::jsonb) as n;
select from public.fill_card_images('{
  "group": 2178,
  "products": [
    {"productId": 165790, "name": "Unit Energy FDY", "number": "118", "image": "https://tcgplayer-cdn.tcgplayer.com/product/165790"},
    {"productId": 165791, "name": "Unit Energy FDY (Secret)", "number": "146", "image": "https://tcgplayer-cdn.tcgplayer.com/product/165791"},
    {"productId": 165001, "name": "Caterpie", "number": "1", "image": "https://tcgplayer-cdn.tcgplayer.com/product/165001"}
  ]}'::jsonb);

-- English extras.
create temp table jumbo as select public.ingest_tcgplayer_extras('{
  "language": "en", "group": 1528, "target": "jumbo", "exclude": [],
  "set": {"id": "tcgplayer-1528", "name": "Jumbo Cards"},
  "cards": [
    {"id": "tcgplayer-90001", "localId": "4", "name": "Charizard", "image": "https://tcgplayer-cdn.tcgplayer.com/product/90001", "tcgplayerId": 90001},
    {"id": "tcgplayer-90002", "localId": "", "name": "Pikachu", "sortOrder": 1, "tcgplayerId": 90002}
  ]}'::jsonb) as n;
create temp table mfb as select public.ingest_tcgplayer_extras('{
  "language": "en", "group": 23330, "target": "mfb", "exclude": [],
  "set": {"id": "tcgplayer-23330", "name": "My First Battle"},
  "cards": [
    {"id": "tcgplayer-523985", "localId": "", "name": "Bulbasaur (Blue Border)", "sortOrder": 1, "image": "https://tcgplayer-cdn.tcgplayer.com/product/523985", "tcgplayerId": 523985},
    {"id": "tcgplayer-523990", "localId": "", "name": "Bulbasaur", "sortOrder": 2, "image": "https://tcgplayer-cdn.tcgplayer.com/product/523990", "tcgplayerId": 523990},
    {"id": "tcgplayer-523986", "localId": "", "name": "Charmander", "sortOrder": 3, "tcgplayerId": 523986}
  ]}'::jsonb) as n;
create temp table kit as select public.ingest_tcgplayer_extras('{
  "language": "en", "group": 2069, "target": "tk-sm-l", "exclude": ["tk-sm-r"],
  "set": {"id": "tcgplayer-2069", "name": "SM Trainer Kit: Lycanroc & Alolan Raichu"},
  "cards": [
    {"id": "tcgplayer-152001", "localId": "1", "name": "Rockruff", "tcgplayerId": 152001},
    {"id": "tcgplayer-152002", "localId": "2", "name": "Pikachu", "tcgplayerId": 152002},
    {"id": "tcgplayer-152003", "localId": "3", "name": "Lycanroc", "tcgplayerId": 152003},
    {"id": "tcgplayer-152004", "localId": "4", "name": "Potion", "tcgplayerId": 152004},
    {"id": "tcgplayer-152005", "localId": "4", "name": "Switch", "tcgplayerId": 152005}
  ]}'::jsonb) as n;
create temp table ereader as select public.ingest_tcgplayer_extras('{
  "language": "en", "group": 24493, "exclude": [],
  "set": {"id": "tcgplayer-24493", "name": "e-Reader Sample Cards", "releaseDate": "2002-09-15"},
  "cards": [{"id": "tcgplayer-600001", "localId": "016", "name": "Pikachu", "tcgplayerId": 600001}]}'::jsonb) as n;
-- Running an extra again changes nothing.
create temp table mfb_again as select public.ingest_tcgplayer_extras('{
  "language": "en", "group": 23330, "target": "mfb", "exclude": [],
  "set": {"id": "tcgplayer-23330", "name": "My First Battle"},
  "cards": [
    {"id": "tcgplayer-523985", "localId": "", "name": "Bulbasaur (Blue Border)", "sortOrder": 1, "image": "https://tcgplayer-cdn.tcgplayer.com/product/523985", "tcgplayerId": 523985},
    {"id": "tcgplayer-523990", "localId": "", "name": "Bulbasaur", "sortOrder": 2, "image": "https://tcgplayer-cdn.tcgplayer.com/product/523990", "tcgplayerId": 523990},
    {"id": "tcgplayer-523986", "localId": "", "name": "Charmander", "sortOrder": 3, "tcgplayerId": 523986}
  ]}'::jsonb) as n;

-- Exact-only fill (the extras' own groups): no name + number guessing.
create temp table exact_only as select public.fill_card_images('{
  "group": 1528, "exactOnly": true,
  "products": [{"productId": 90100, "name": "Pinsir", "number": "1", "image": "https://tcgplayer-cdn.tcgplayer.com/product/90100"}]}'::jsonb) as n;

-- Runs that needed a retry or failed.
select from public.record_ingest_run('{"source": "tcgdex", "language": "en", "set": "sv08", "status": "retried", "error": "TCGdex 502"}'::jsonb);
create temp table health_before as select public.catalog_health() as h;
select from public.record_ingest_run('{"source": "tcgplayer", "language": "ja", "set": "tcgplayer-1", "status": "error", "error": "tcgcsv 500"}'::jsonb);
-- A set that lost cards since the source last listed them.
update public.set_coverage set upstream_listed = our_cards + 2
where set_id = (select id from public.card_sets where tcgdex_id = 'xy4');
create temp table health as select public.catalog_health() as h;

create temp table checks (name text, ok boolean);
insert into checks values
  ('numberless cards stored', (select n from jungle) = 4
     and (select number from public.cards where tcgdex_id = 'tcgplayer-576610') = ''),
  ('numberless set order from payload',
     (select array_agg(c.name order by o) from public.set_cards((select id from public.card_sets where tcgdex_id = 'tcgplayer-23722'))
        with ordinality as c(id, tcgdex_id, name, number, language, rarity, image_base, set_name, set_total, variants, o))
     = array['Bellsprout', 'Bellsprout (Holo)', 'Weedle', 'Potion']),
  ('numberless twin borrows the plain picture',
     (select image_base from public.cards where tcgdex_id = 'tcgplayer-576611') = 'https://tcgplayer-cdn.tcgplayer.com/product/576610'
     and (select borrowed_from_card_id from public.cards where tcgdex_id = 'tcgplayer-576611')
         = (select id from public.cards where tcgdex_id = 'tcgplayer-576610')
     and (select image_source from public.cards where tcgdex_id = 'tcgplayer-576611') = 'tcgplayer'),
  ('no twin, no picture', (select image_base from public.cards where tcgdex_id = 'tcgplayer-576630') is null),
  ('promo codes numbered apart', (select array_agg(number order by number) from public.cards where tcgdex_id in ('tcgplayer-700010', 'tcgplayer-700020'))
     = array['M-P 1', 'M-P 2']),
  ('picture sources recorded', (select image_source from public.cards where tcgdex_id = 'tcgplayer-576610') = 'tcgplayer'
     and (select image_source from public.cards where tcgdex_id = 'xy4-1') is null),
  ('exact link fills the picture', (select n from exact_fill) = 1
     and (select image_base from public.cards where tcgdex_id = 'cel25c-4_A') = 'https://tcgplayer-cdn.tcgplayer.com/product/250311'
     and (select image_source from public.cards where tcgdex_id = 'cel25c-4_A') = 'tcgplayer'),
  ('multi-set group: a-suffix cards filled', (select n from alt_art) = 2
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'xy4-65a') = '148340'
     and (select image_base from public.cards where tcgdex_id = 'xy4-24a') = 'https://tcgplayer-cdn.tcgplayer.com/product/131696'),
  ('multi-set group: no guess beyond exact names', (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'xy4-1') is null),
  ('name spellings', public.card_name_key('Gyarados ☆ δ') = public.card_name_key('Gyarados Star (Delta Species)')
     and public.card_name_key('δ Rainbow Energy') = public.card_name_key('Delta Rainbow Energy')
     and public.card_name_key('Nidoran♀ δ') = public.card_name_key('Nidoran F (Delta Species)')
     and public.card_name_key('Nidoran♂') <> public.card_name_key('Nidoran♀')
     and public.card_name_key('Unit Energy GrassFireWater') = public.card_name_key('Unit Energy GRW')
     and public.card_name_key('Unit Energy LightningPsychicMetal') = public.card_name_key('Unit Energy LPM')
     and public.card_name_key('Basic Grass Energy') = public.card_name_key('Grass Energy')),
  ('star and delta cards linked', (select n from spelled) = 2
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'ex13-102') = '86003'
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'ex13-98') = '84754'
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'ex13-56') = '87722'),
  ('unit energy linked', (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'sm6-118') = '165790'
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'sm6-146') = '165791'),
  ('hand-kept link applied', (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'xy12-109') = '124122'),
  ('extras fill an empty TCGdex set', (select n from jumbo) = 2
     and (select count(*) from public.cards k join public.card_sets s on s.id = k.set_id where s.tcgdex_id = 'jumbo') = 2
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'tcgplayer-90001') = '90001'),
  ('extras add numberless cards beyond those TCGdex lists', (select n from mfb) = 2
     and (select count(*) from public.cards k join public.card_sets s on s.id = k.set_id
          where s.tcgdex_id = 'mfb' and public.card_name_key(k.name) = 'bulbasaur') = 2
     and exists (select 1 from public.cards where tcgdex_id = 'tcgplayer-523986')
     and (select sort_number from public.cards where tcgdex_id = 'tcgplayer-523986') > 10000),
  ('extras re-run in place', (select n from mfb_again) = 2
     and (select count(*) from public.cards k join public.card_sets s on s.id = k.set_id where s.tcgdex_id = 'mfb') = 4),
  ('kit: only open numbers, never the other deck, never ambiguous', (select n from kit) = 1
     and exists (select 1 from public.cards where tcgdex_id = 'tcgplayer-152003')
     and not exists (select 1 from public.cards where tcgdex_id in ('tcgplayer-152001', 'tcgplayer-152002', 'tcgplayer-152004', 'tcgplayer-152005'))),
  ('extras without a target become their own set', (select n from ereader) = 1
     and (select language from public.card_sets where tcgdex_id = 'tcgplayer-24493') = 'en'
     and (select provider_ids->>'tcgplayer' from public.card_sets where tcgdex_id = 'tcgplayer-24493') = '24493'),
  ('exact-only fill never guesses', (select n from exact_only) = 0
     and (select image_base from public.cards where tcgdex_id = 'xy4-1') is null),
  ('coverage counts cards, pictures and links',
     (select our_cards from public.set_coverage v join public.card_sets s on s.id = v.set_id where s.tcgdex_id = 'tcgplayer-23722') = 4
     and (select missing_image from public.set_coverage v join public.card_sets s on s.id = v.set_id where s.tcgdex_id = 'tcgplayer-23722') = 1
     and (select upstream_listed from public.set_coverage v join public.card_sets s on s.id = v.set_id where s.tcgdex_id = 'tcgplayer-23722') = 4
     and (select upstream_total from public.set_coverage v join public.card_sets s on s.id = v.set_id where s.tcgdex_id = 'jumbo') = 160
     and (select source from public.set_coverage v join public.card_sets s on s.id = v.set_id where s.tcgdex_id = 'jumbo') = 'tcgdex'
     and (select missing_link from public.set_coverage v join public.card_sets s on s.id = v.set_id where s.tcgdex_id = 'sm6') = 0),
  ('run status recorded', (select status from public.ingestion_runs where set_tcgdex_id = 'sv08') = 'retried'
     and (select error from public.ingestion_runs where set_tcgdex_id = 'tcgplayer-1') = 'tcgcsv 500'
     and (select count(*) from public.ingestion_runs where status = 'ok') > 0),
  ('health ok before a failure', ((select h from health_before)->>'ok')::boolean
     and ((select h from health_before)->>'retried_runs_24h')::int = 1),
  ('health reports gaps and failures', not ((select h from health)->>'ok')::boolean
     and ((select h from health)->>'failed_runs_24h')::int = 1
     and ((select h from health)->>'sets_missing_cards')::int = 1
     and ((select h from health)->>'cards_missing')::int = 2
     and ((select h from health)->'worst_sets'->0->>'set') = 'xy4'
     and ((select h from health)->>'sets_short_upstream')::int >= 1);

do $$
begin
  begin
    perform public.record_ingest_run('{"status": "ok"}'::jsonb);
    raise exception 'record_ingest_run accepted status ok';
  exception when raise_exception then
    if sqlerrm like 'record_ingest_run accepted%' then raise; end if;
  end;
  set local role anon;
  begin
    perform public.catalog_health();
    raise exception 'anon was able to read catalog health';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.set_coverage;
    raise exception 'anon was able to read set coverage';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.ingest_tcgplayer_extras('{"language": "en", "cards": []}'::jsonb);
    raise exception 'anon was able to ingest extras';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.record_ingest_run('{"status": "error"}'::jsonb);
    raise exception 'anon was able to record runs';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;

rollback;
