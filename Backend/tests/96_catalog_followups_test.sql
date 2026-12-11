-- Catalog follow-up tests (20261220000000_catalog_followups.sql): alternate-art
-- links by exact name, TCGplayer-sourced cards left alone by the matcher, and
-- duplicate TCGplayer listings hidden without deleting anything.
\set ON_ERROR_STOP 1
begin;

-- TCGdex lists some "a" promos in Yellow A Alternate and others under their own sets.
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "xya", "name": "Yellow A Alternate", "releaseDate": "2014-01-01", "cardCount": {"total": 6, "official": 6}},
  "cards": [
    {"id": "xya-24a", "localId": "24a", "name": "M Manectric-EX", "image": "https://assets.tcgdex.net/en/xy/xya/24a"},
    {"id": "xya-28a", "localId": "28a", "name": "Jolteon-EX", "image": "https://assets.tcgdex.net/en/xy/xya/28a"},
    {"id": "xya-55a", "localId": "55a", "name": "M Lucario-EX", "image": "https://assets.tcgdex.net/en/xy/xya/55a"}
  ]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "xy4", "name": "Phantom Forces", "releaseDate": "2014-11-05", "cardCount": {"total": 124, "official": 119}},
  "cards": [
    {"id": "xy4-24a", "localId": "24a", "name": "M Manectric EX", "image": "https://assets.tcgdex.net/en/xy/xy4/24a"},
    {"id": "xy4-65a", "localId": "65a", "name": "Aegislash EX", "image": "https://assets.tcgdex.net/en/xy/xy4/65a"},
    {"id": "xy4-65", "localId": "65", "name": "Aegislash EX"}
  ]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "xy6", "name": "Roaring Skies", "releaseDate": "2015-05-06", "cardCount": {"total": 110, "official": 108}},
  "cards": [{"id": "xy6-77a", "localId": "77a", "name": "Shaymin EX", "image": "https://assets.tcgdex.net/en/xy/xy6/77a"}]}'::jsonb);

-- Jumbo cards from TCGplayer: their own links; one has no picture yet.
select from public.ingest_tcgdex_set('{
  "language": "en", "set": {"id": "jumbo", "name": "Jumbo cards", "cardCount": {"total": 160}}, "cards": []}'::jsonb);
select from public.ingest_tcgplayer_extras('{
  "language": "en", "group": 1528, "target": "jumbo", "exclude": [],
  "set": {"id": "tcgplayer-1528", "name": "Jumbo Cards"},
  "cards": [
    {"id": "tcgplayer-152939", "localId": "055a", "name": "M Lucario EX", "tcgplayerId": 152939},
    {"id": "tcgplayer-152940", "localId": "024a", "name": "M Manectric EX", "image": "https://tcgplayer-cdn.tcgplayer.com/product/152940", "tcgplayerId": 152940}
  ]}'::jsonb);

-- Alternate Art Promos: xya scores best (3 cards), the rest sit in other sets.
create temp table alt as select public.fill_card_images('{
  "group": 1938,
  "products": [
    {"productId": 131696, "name": "M Manectric EX", "number": "024a", "image": "https://tcgplayer-cdn.tcgplayer.com/product/131696"},
    {"productId": 131697, "name": "Jolteon EX", "number": "028a", "image": "https://tcgplayer-cdn.tcgplayer.com/product/131697"},
    {"productId": 131695, "name": "M Lucario EX", "number": "055a", "image": "https://tcgplayer-cdn.tcgplayer.com/product/131695"},
    {"productId": 148340, "name": "Aegislash EX", "number": "065a", "image": "https://tcgplayer-cdn.tcgplayer.com/product/148340"},
    {"productId": 148350, "name": "Shaymin EX", "number": "077a", "image": "https://tcgplayer-cdn.tcgplayer.com/product/148350"}
  ]}'::jsonb) as n;

-- smI-style group: TCGplayer lists Guzma 031 twice (once per deck) and Eevee GX 017 twice.
select from public.ingest_tcgplayer_set('{
  "language": "ja",
  "set": {"id": "tcgplayer-23999", "name": "smI: Starter Set", "cardCount": {"total": 5}},
  "cards": [
    {"id": "tcgplayer-600689", "localId": "031", "name": "Guzma", "tcgplayerId": 600689},
    {"id": "tcgplayer-596701", "localId": "031", "name": "Guzma", "image": "https://tcgplayer-cdn.tcgplayer.com/product/596701", "tcgplayerId": 596701},
    {"id": "tcgplayer-596687", "localId": "017", "name": "Eevee GX", "image": "https://tcgplayer-cdn.tcgplayer.com/product/596687", "tcgplayerId": 596687},
    {"id": "tcgplayer-600675", "localId": "017", "name": "Eevee GX", "image": "https://tcgplayer-cdn.tcgplayer.com/product/600675", "tcgplayerId": 600675},
    {"id": "tcgplayer-596700", "localId": "030", "name": "Hau", "tcgplayerId": 596700}
  ]}'::jsonb);
-- Prices exist for both listings; nothing about them changes.
select from public.ingest_card_prices('{"language": "ja", "set": "tcgplayer-23999", "cards": [
  {"tcgdexId": "tcgplayer-600689", "prices": [{"source": "tcgplayer", "currency": "USD", "variant": "normal", "market": 0.5}]},
  {"tcgdexId": "tcgplayer-596701", "prices": [{"source": "tcgplayer", "currency": "USD", "variant": "normal", "market": 0.4}]}]}'::jsonb);
-- A second ingest of the same group keeps the same choice.
select from public.ingest_tcgplayer_set('{
  "language": "ja",
  "set": {"id": "tcgplayer-23999", "name": "smI: Starter Set", "cardCount": {"total": 5}},
  "cards": [
    {"id": "tcgplayer-596701", "localId": "031", "name": "Guzma", "image": "https://tcgplayer-cdn.tcgplayer.com/product/596701", "tcgplayerId": 596701},
    {"id": "tcgplayer-600689", "localId": "031", "name": "Guzma", "tcgplayerId": 600689},
    {"id": "tcgplayer-600675", "localId": "017", "name": "Eevee GX", "image": "https://tcgplayer-cdn.tcgplayer.com/product/600675", "tcgplayerId": 600675},
    {"id": "tcgplayer-596687", "localId": "017", "name": "Eevee GX", "image": "https://tcgplayer-cdn.tcgplayer.com/product/596687", "tcgplayerId": 596687},
    {"id": "tcgplayer-596700", "localId": "030", "name": "Hau", "tcgplayerId": 596700}
  ]}'::jsonb);

create temp table smi_cards as
  select * from public.set_cards((select id from public.card_sets where tcgdex_id = 'tcgplayer-23999'));

create temp table checks (name text, ok boolean);
insert into checks values
  ('a-cards in the best set linked', (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'xya-24a') = '131696'),
  ('a-cards outside the best set linked by exact name',
     (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'xy4-65a') = '148340'
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'xy6-77a') = '148350'
     and (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'xy4-24a') = '131696'),
  ('a plain number never takes the a-card', (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'xy4-65') is null),
  ('tcgdex pictures kept', (select image_base from public.cards where tcgdex_id = 'xy4-65a') = 'https://assets.tcgdex.net/en/xy/xy4/65a'),
  ('jumbo cards keep their own link and get no promo picture',
     (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'tcgplayer-152939') = '152939'
     and (select image_base from public.cards where tcgdex_id = 'tcgplayer-152939') is null
     and (select image_base from public.cards where tcgdex_id = 'tcgplayer-152940') = 'https://tcgplayer-cdn.tcgplayer.com/product/152940'),
  ('duplicates point at the lowest product id',
     (select duplicate_of from public.cards where tcgdex_id = 'tcgplayer-600689') = (select id from public.cards where tcgdex_id = 'tcgplayer-596701')
     and (select duplicate_of from public.cards where tcgdex_id = 'tcgplayer-600675') = (select id from public.cards where tcgdex_id = 'tcgplayer-596687')
     and (select duplicate_of from public.cards where tcgdex_id = 'tcgplayer-596701') is null
     and (select duplicate_of from public.cards where tcgdex_id = 'tcgplayer-596700') is null),
  ('set lists show each card once', (select count(*) from smi_cards) = 3
     and (select array_agg(tcgdex_id order by tcgdex_id) from smi_cards) = array['tcgplayer-596687', 'tcgplayer-596700', 'tcgplayer-596701']),
  ('search shows each card once', (select count(*) from public.search_cards('guzma', 'ja')) = 1
     and (select tcgdex_id from public.search_cards('guzma', 'ja')) = 'tcgplayer-596701'),
  ('nothing deleted', (select count(*) from public.cards c join public.card_sets s on s.id = c.set_id where s.tcgdex_id = 'tcgplayer-23999') = 5
     and (select count(*) from public.latest_prices l join public.cards c on c.id = l.card_id
          where c.tcgdex_id in ('tcgplayer-600689', 'tcgplayer-596701')) = 2),
  ('english tcgdex cards are never marked', not exists (select 1 from public.cards where language = 'en' and duplicate_of is not null));

do $$
begin
  set local role anon;
  begin
    perform public.mark_duplicate_cards(gen_random_uuid());
    raise exception 'anon was able to mark duplicates';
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
