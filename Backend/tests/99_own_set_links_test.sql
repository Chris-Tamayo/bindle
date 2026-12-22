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

rollback;
