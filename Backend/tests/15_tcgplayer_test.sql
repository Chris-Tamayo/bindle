-- TCGplayer catalog tests: English image backfill and Japanese sets.
\set ON_ERROR_STOP 1
begin;

-- English sets as TCGdex gives them, some cards without images.
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "swsh12tg", "name": "Silver Tempest Trainer Gallery", "releaseDate": "2022-11-11"},
  "cards": [
    {"id": "swsh12tg-TG01", "localId": "TG01", "name": "Braixen"},
    {"id": "swsh12tg-TG02", "localId": "TG02", "name": "Milotic"},
    {"id": "swsh12tg-TG03", "localId": "TG03", "name": "Flapple", "image": "https://assets.tcgdex.net/en/swsh/swsh12tg/TG03"},
    {"id": "swsh12tg-TG04", "localId": "TG04", "name": "Rapidash"}
  ]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "sve", "name": "Scarlet & Violet Energies", "releaseDate": "2023-03-31"},
  "cards": [{"id": "sve-1", "localId": "1", "name": "Grass Energy"}, {"id": "sve-2", "localId": "2", "name": "Fire Energy"}]}'::jsonb);
-- Another set where a Braixen TG01 would collide by name + number.
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "other", "name": "Other", "releaseDate": "2020-01-01"},
  "cards": [{"id": "other-TG01", "localId": "TG01", "name": "Braixen"}, {"id": "other-2", "localId": "2", "name": "Fire Energy"}]}'::jsonb);

create temp table filled as select public.fill_card_images('{
  "group": 17674,
  "products": [
    {"productId": 451001, "name": "Braixen", "number": "TG01", "image": "https://tcgplayer-cdn.tcgplayer.com/product/451001"},
    {"productId": 451002, "name": "Milotic", "number": "TG02", "image": "https://tcgplayer-cdn.tcgplayer.com/product/451002"},
    {"productId": 451003, "name": "Flapple", "number": "TG03", "image": "https://tcgplayer-cdn.tcgplayer.com/product/451003"},
    {"productId": 451004, "name": "Rapidash", "number": "TG04", "image": "https://tcgplayer-cdn.tcgplayer.com/product/451004"}
  ]}'::jsonb) as n;

-- Already-imaged cards get mapped to their TCGplayer product, image untouched;
-- the plain printing wins over a labeled one.
create temp table mapped as select public.fill_card_images('{
  "group": 17674,
  "products": [
    {"productId": 451003, "name": "Flapple", "number": "TG03", "image": "https://tcgplayer-cdn.tcgplayer.com/product/451003"},
    {"productId": 451099, "name": "Flapple (Cosmos Holo)", "number": "TG03", "image": "https://tcgplayer-cdn.tcgplayer.com/product/451099"},
    {"productId": 451001, "name": "Braixen", "number": "TG01"},
    {"productId": 451002, "name": "Milotic", "number": "TG02"}
  ]}'::jsonb) as n;

create temp table energy as select public.fill_card_images('{
  "group": 24382,
  "products": [
    {"productId": 510001, "name": "Basic Grass Energy", "number": "001", "image": "https://tcgplayer-cdn.tcgplayer.com/product/510001"},
    {"productId": 510002, "name": "Basic Fire Energy", "number": "002", "image": "https://tcgplayer-cdn.tcgplayer.com/product/510002"}
  ]}'::jsonb) as n;

-- Japanese group from TCGplayer.
create temp table ja as select public.ingest_tcgplayer_set('{
  "language": "ja",
  "set": {"id": "tcgplayer-24567", "name": "M7: Aura Seeker", "serie": {"name": "Mega Evolution"}, "releaseDate": "2026-11-28", "cardCount": {"total": 2}},
  "cards": [
    {"id": "tcgplayer-735176", "localId": "011", "name": "Accelgor", "rarity": "Uncommon", "image": "https://tcgplayer-cdn.tcgplayer.com/product/735176", "tcgplayerId": 735176},
    {"id": "tcgplayer-735178", "localId": "013", "name": "Ninetales", "image": "https://tcgplayer-cdn.tcgplayer.com/product/735178", "tcgplayerId": 735178}
  ]}'::jsonb) as n;
-- Re-run updates in place.
select from public.ingest_tcgplayer_set('{
  "language": "ja",
  "set": {"id": "tcgplayer-24567", "name": "M7: Aura Seeker", "cardCount": {"total": 2}},
  "cards": [{"id": "tcgplayer-735176", "localId": "011", "name": "Accelgor", "tcgplayerId": 735176}]}'::jsonb);
-- Variant label stored; a product that lost its picture loses its image.
select from public.ingest_tcgplayer_set('{
  "language": "ja",
  "set": {"id": "tcgplayer-24567", "name": "M7: Aura Seeker", "cardCount": {"total": 3}},
  "cards": [
    {"id": "tcgplayer-735176", "localId": "011", "name": "Accelgor", "rarity": "Uncommon", "image": "https://tcgplayer-cdn.tcgplayer.com/product/735176", "tcgplayerId": 735176},
    {"id": "tcgplayer-735178", "localId": "013", "name": "Ninetales", "tcgplayerId": 735178},
    {"id": "tcgplayer-735179", "localId": "013", "name": "Ninetales (Master Ball Pattern)", "variant": "Master Ball Pattern", "image": "https://tcgplayer-cdn.tcgplayer.com/product/735179", "tcgplayerId": 735179}
  ]}'::jsonb);
create temp table sealed as select public.ingest_tcgplayer_set('{
  "language": "ja", "set": {"id": "tcgplayer-99", "name": "Sealed only"}, "cards": []}'::jsonb) as n;

select from public.ingest_card_prices('{"language": "ja", "set": "tcgplayer-24567", "cards": [
  {"tcgdexId": "tcgplayer-735176", "prices": [{"source": "tcgplayer", "currency": "USD", "variant": "normal", "market": 0.18}]}]}'::jsonb);

create temp table history as select public.import_price_history('{"date": "2024-06-01", "rows": [
  [451003, "Holofoil", 3.5, 2, 3, 9], [451003, "Reverse Holofoil", 1.25, null, null, null], [999999, "Normal", 1, null, null, null],
  [735176, "Normal", 0.2, null, null, null], [451001, "Normal", 0, null, null, null]]}'::jsonb) as n;
create temp table history_again as select public.import_price_history('{"date": "2024-06-01", "rows": [[451003, "Holofoil", 3.5, 2, 3, 9]]}'::jsonb) as n;

create temp table checks (name text, ok boolean);
insert into checks values
  ('number key', public.card_number_key('TG01') = 'TG1' and public.card_number_key('001') = '1'
     and public.card_number_key('SV001') = 'SV1' and public.card_number_key('10') = '10' and public.card_number_key('sv-p') = 'SV-P'),
  ('name key', public.card_name_key('Basic Grass Energy') = public.card_name_key('Grass Energy')
     and public.card_name_key('Professor''s Research (Professor Sada)') = public.card_name_key('Professor''s Research')),
  ('trainer gallery filled', (select n from filled) = 3
     and (select image_base from public.cards where tcgdex_id = 'swsh12tg-TG01') = 'https://tcgplayer-cdn.tcgplayer.com/product/451001'
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'swsh12tg-TG01') = '451001'),
  ('tcgdex image kept', (select image_base from public.cards where tcgdex_id = 'swsh12tg-TG03') = 'https://assets.tcgdex.net/en/swsh/swsh12tg/TG03'),
  ('a lone name + number match in another set is not filled',
     (select image_base from public.cards where tcgdex_id = 'other-TG01') is null
     and (select image_base from public.cards where tcgdex_id = 'other-2') is null),
  ('basic energy matches', (select n from energy) = 2
     and (select image_base from public.cards where tcgdex_id = 'sve-1') = 'https://tcgplayer-cdn.tcgplayer.com/product/510001'),
  ('japanese set loaded with english names', (select n from ja) = 2
     and (select name from public.card_sets where tcgdex_id = 'tcgplayer-24567') = 'M7: Aura Seeker'
     and (select series_name from public.card_sets where tcgdex_id = 'tcgplayer-24567') = 'Mega Evolution'
     and (select release_date from public.card_sets where tcgdex_id = 'tcgplayer-24567') = '2026-11-28'),
  ('japanese re-run keeps image, rarity and date',
     (select image_base from public.cards where tcgdex_id = 'tcgplayer-735176') = 'https://tcgplayer-cdn.tcgplayer.com/product/735176'
     and (select rarity from public.cards where tcgdex_id = 'tcgplayer-735176') = 'Uncommon'
     and (select count(*) from public.cards where tcgdex_id = 'tcgplayer-735176') = 1
     and (select release_date from public.card_sets where tcgdex_id = 'tcgplayer-24567') is not null),
  ('variant stored', (select variant from public.cards where tcgdex_id = 'tcgplayer-735179') = 'Master Ball Pattern'
     and (select variant from public.cards where tcgdex_id = 'tcgplayer-735176') = 'normal'),
  ('dropped picture cleared', (select image_base from public.cards where tcgdex_id = 'tcgplayer-735178') is null),
  ('existing images mapped, not replaced', (select n from mapped) = 0
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'swsh12tg-TG03') = '451003'
     and (select image_base from public.cards where tcgdex_id = 'swsh12tg-TG03') = 'https://assets.tcgdex.net/en/swsh/swsh12tg/TG03'),
  ('history imported by product id', (select n from history) = 3 and (select n from history_again) = 0
     and exists (select 1 from public.price_snapshots s join public.cards c on c.id = s.card_id
       where c.tcgdex_id = 'swsh12tg-TG03' and s.variant = 'reverse-holofoil' and s.market_price = 1.25
         and s.captured_at = '2024-06-01 20:00+00')),
  ('history does not touch latest prices', not exists (select 1 from public.latest_prices l join public.cards c on c.id = l.card_id
     where c.tcgdex_id = 'swsh12tg-TG03')),
  ('sealed-only group skipped', (select n from sealed) = 0 and not exists (select 1 from public.card_sets where tcgdex_id = 'tcgplayer-99')),
  ('japanese search in english', exists (select 1 from public.search_cards('accelgor', 'ja'))),
  ('japanese price', exists (select 1 from public.latest_prices l join public.cards c on c.id = l.card_id
     where c.tcgdex_id = 'tcgplayer-735176' and l.market_price = 0.18));

do $$
begin
  set local role anon;
  begin
    perform public.fill_card_images('{"products": []}'::jsonb);
    raise exception 'anon was able to fill images';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.ingest_tcgplayer_set('{"language":"ja","set":{"id":"x","name":"x"},"cards":[]}'::jsonb);
    raise exception 'anon was able to ingest';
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
