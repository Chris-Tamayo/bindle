-- A card links to its own set's TCGplayer product, not a reprint
-- (20261231000200_own_set_links.sql), whichever group is read first.
\set ON_ERROR_STOP 1
begin;

select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "zz5", "name": "Test Prism", "cardCount": {"total": 5, "official": 156}},
  "cards": [
    {"id": "zz5-23", "localId": "23", "name": "Infernape"},
    {"id": "zz5-34", "localId": "34", "name": "Empoleon", "image": "https://assets.tcgdex.net/en/sm/zz5/34"},
    {"id": "zz5-83", "localId": "83", "name": "Magnezone", "image": "https://assets.tcgdex.net/en/sm/zz5/83"},
    {"id": "zz5-119", "localId": "119", "name": "Cynthia", "image": "https://assets.tcgdex.net/en/sm/zz5/119"},
    {"id": "zz5-120", "localId": "120", "name": "Volkner", "image": "https://assets.tcgdex.net/en/sm/zz5/120"}
  ]}'::jsonb);
-- Links from before reprints were flagged: Magnezone to a reprint, Cynthia to a hand-picked product.
update public.cards set provider_ids = provider_ids || '{"tcgplayer": 9983}' where tcgdex_id = 'zz5-83';
insert into public.card_link_overrides (language, set_tcgdex_id, number, tcgplayer_id) values ('en', 'zz5', '119', 99119);
-- TCGdex names Volkner's product itself.
update public.cards set provider_ids = provider_ids || '{"tcgplayer": 99120, "tcgplayer_printings": {"normal": 99120}}' where tcgdex_id = 'zz5-120';

create function pg_temp.link(card text) returns text language sql as
  $$ select provider_ids->>'tcgplayer' || case when provider_ids ? 'tcgplayer_reprint' then ' reprint' else '' end
     from public.cards where tcgdex_id = card $$;
create function pg_temp.check_link(card text, expected text) returns void language plpgsql as $$
begin
  if pg_temp.link(card) is distinct from expected then
    raise exception '% links to %, expected %', card, pg_temp.link(card), expected;
  end if;
end $$;

-- League & Championship Cards, read before the set.
create temp table league as select public.fill_card_images('{"group": 1539, "products": [
  {"productId": 9923, "name": "Infernape (Pokemon League)", "number": "23", "reprint": true, "image": "https://tcgplayer-cdn.tcgplayer.com/product/9923"},
  {"productId": 9934, "name": "Empoleon (Pokemon League)", "number": "34", "reprint": true, "image": "https://tcgplayer-cdn.tcgplayer.com/product/9934"},
  {"productId": 9983, "name": "Magnezone (League Challenge)", "number": "83", "reprint": true, "image": "https://tcgplayer-cdn.tcgplayer.com/product/9983"},
  {"productId": 99119, "name": "Cynthia (Regional Championships)", "number": "119", "reprint": true, "image": "https://tcgplayer-cdn.tcgplayer.com/product/99119"},
  {"productId": 99121, "name": "Volkner (Pokemon League)", "number": "120", "reprint": true, "image": "https://tcgplayer-cdn.tcgplayer.com/product/99121"}
]}'::jsonb) as n;
select pg_temp.check_link('zz5-23', '9923 reprint');
select pg_temp.check_link('zz5-34', '9934 reprint');
select pg_temp.check_link('zz5-83', '9983 reprint');
select pg_temp.check_link('zz5-120', '99120');

-- The set itself.
create temp table own as select public.fill_card_images('{"group": 2178, "products": [
  {"productId": 123, "name": "Infernape", "number": "23", "image": "https://tcgplayer-cdn.tcgplayer.com/product/123"},
  {"productId": 134, "name": "Empoleon", "number": "34", "image": "https://tcgplayer-cdn.tcgplayer.com/product/134"},
  {"productId": 183, "name": "Magnezone", "number": "83"},
  {"productId": 219, "name": "Cynthia", "number": "119"},
  {"productId": 220, "name": "Volkner", "number": "120"}
]}'::jsonb) as n;
select pg_temp.check_link('zz5-23', '123');
select pg_temp.check_link('zz5-34', '134');
select pg_temp.check_link('zz5-83', '183');
select pg_temp.check_link('zz5-120', '99120');
do $$ begin
  if pg_temp.link('zz5-119') not like '99119%' then raise exception 'the hand-picked link was replaced'; end if;
  if (select image_base from public.cards where tcgdex_id = 'zz5-23') <> 'https://tcgplayer-cdn.tcgplayer.com/product/123' then
    raise exception 'the reprint''s picture stayed after its link was replaced'; end if;
  if (select image_base from public.cards where tcgdex_id = 'zz5-34') <> 'https://assets.tcgdex.net/en/sm/zz5/34' then
    raise exception 'a TCGdex picture was replaced'; end if;
end $$;

-- Reading the reprints again, or another group that isn't one, changes nothing.
select from public.fill_card_images('{"group": 1539, "products": [
  {"productId": 9923, "name": "Infernape (Pokemon League)", "number": "23", "reprint": true, "image": "https://tcgplayer-cdn.tcgplayer.com/product/9923"},
  {"productId": 9934, "name": "Empoleon (Pokemon League)", "number": "34", "reprint": true},
  {"productId": 9983, "name": "Magnezone (League Challenge)", "number": "83", "reprint": true}]}'::jsonb);
select from public.fill_card_images('{"group": 1, "products": [
  {"productId": 7723, "name": "Infernape", "number": "23"},
  {"productId": 7734, "name": "Empoleon", "number": "34"},
  {"productId": 7783, "name": "Magnezone", "number": "83"}]}'::jsonb);
select pg_temp.check_link('zz5-23', '123');
select pg_temp.check_link('zz5-34', '134');
select pg_temp.check_link('zz5-83', '183');

-- TCGdex links every printing itself: the main link is never a reprint when
-- another printing isn't one, whichever arrives first.
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "zz1", "name": "Test HeartGold", "cardCount": {"total": 4, "official": 123}},
  "cards": [
    {"id": "zz1-1", "localId": "1", "name": "Arcanine"},
    {"id": "zz1-4", "localId": "4", "name": "Metagross"},
    {"id": "zz1-8", "localId": "8", "name": "Noctowl"},
    {"id": "zz1-9", "localId": "9", "name": "Heat Factory ◇"}
  ]}'::jsonb);
select from public.ingest_card_prices('{"language": "en", "set": "zz1", "cards": [
  {"tcgdexId": "zz1-1", "tcgplayerIds": {"normal": 8801, "holo": 801, "reverse": 801}},
  {"tcgdexId": "zz1-4", "tcgplayerIds": {"holo-cracked-ice": 8804, "reverse": 804}}]}'::jsonb);
select pg_temp.check_link('zz1-1', '8801');
select from public.fill_card_images('{"group": 1840, "products": [
  {"productId": 8801, "name": "Arcanine (Non-Holo)", "number": "1", "reprint": true},
  {"productId": 8804, "name": "Metagross (Cracked Ice Holo)", "number": "4", "reprint": true},
  {"productId": 8808, "name": "Noctowl (Non-Holo)", "number": "8", "reprint": true}]}'::jsonb);
select pg_temp.check_link('zz1-1', '801');
select pg_temp.check_link('zz1-4', '804');
select from public.ingest_card_prices('{"language": "en", "set": "zz1", "cards": [
  {"tcgdexId": "zz1-1", "tcgplayerIds": {"normal": 8801, "holo": 801}},
  {"tcgdexId": "zz1-8", "tcgplayerIds": {"normal": 8808, "holo": 808}},
  {"tcgdexId": "zz1-9", "prices": []}]}'::jsonb);
select pg_temp.check_link('zz1-1', '801');
select pg_temp.check_link('zz1-8', '808');
do $$ begin
  if public.main_tcgplayer_link('{"normal": 8801, "holo": 8808}') <> '8801' then
    raise exception 'with only reprints, the normal printing should stay'; end if;
  if public.card_name_key('Heat Factory ◇') <> public.card_name_key('Heat Factory Prism Star') then
    raise exception 'the prism star sign should read as its name'; end if;
end $$;

rollback;
