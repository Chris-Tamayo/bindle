-- Prices, master sets and Buy Now (PRD Phase 6 acceptance: missing prices are
-- unavailable, never zero; Buy Now opens the right marketplace with tracking
-- when a program is enabled; ranking doesn't change with affiliate on or off).
\set ON_ERROR_STOP 1
begin;

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

-- Catalog: Neo Revelation (en) and a Japanese set with its own numbering.
select public.ingest_tcgdex_set('{"language":"en","set":{"id":"neo3","name":"Neo Revelation","cardCount":{"total":66}},
  "cards":[{"id":"neo3-6","localId":"6","name":"Entei"},{"id":"neo3-10","localId":"10","name":"Raikou"},
           {"id":"neo3-2","localId":"2","name":"Celebi"},{"id":"neo3-TG1","localId":"TG1","name":"Shining Gyarados"}]}');
select public.ingest_tcgdex_set('{"language":"ja","set":{"id":"SV2a","name":"ポケモンカード151"},
  "cards":[{"id":"SV2a-025","localId":"025","name":"ピカチュウ"}]}');

-- Prices: Entei has holo + reverse; Raikou has only Cardmarket EUR; Celebi none.
select public.ingest_card_prices('{"language":"en","set":"neo3","cards":[
  {"tcgdexId":"neo3-6","rarity":"Rare Holo","prices":[
    {"source":"tcgplayer","currency":"USD","variant":"reverse-holofoil","market":9.5},
    {"source":"tcgplayer","currency":"USD","variant":"holofoil","market":52.35,"low":40,"updated":"2026-12-08T20:07:54Z"},
    {"source":"cardmarket","currency":"EUR","variant":"normal","market":31.2}]},
  {"tcgdexId":"neo3-10","prices":[{"source":"cardmarket","currency":"EUR","variant":"normal","market":12}]},
  {"tcgdexId":"neo3-2","prices":[]},
  {"tcgdexId":"unknown-card","prices":[{"source":"tcgplayer","currency":"USD","variant":"normal","market":1}]}]}');

insert into checks values ('rarity filled from card detail',
  (select rarity from public.cards where tcgdex_id = 'neo3-6') = 'Rare Holo');
insert into checks values ('history kept per card, source and printing',
  (select count(*) from public.price_history) = 4);

-- A second refresh updates latest, keeps history.
select public.ingest_card_prices('{"language":"en","set":"neo3","cards":[
  {"tcgdexId":"neo3-6","prices":[{"source":"tcgplayer","currency":"USD","variant":"holofoil","market":55}]}]}');
insert into checks values ('latest price updated',
  (select market_price from public.latest_prices l join public.cards c on c.id = l.card_id
    where c.tcgdex_id = 'neo3-6' and l.variant = 'holofoil') = 55);
insert into checks values ('same-day refresh updates the day''s history row',
  (select count(*) from public.price_history) = 4
  and (select h.market_price from public.price_history h join public.cards c on c.id = h.card_id
        where c.tcgdex_id = 'neo3-6' and h.variant = 'holofoil') = 55);
insert into checks values ('price run logged',
  (select count(*) from public.ingestion_runs where source = 'tcgdex-prices') = 2);

set local role anon;
create temp table priced as
select public.card_prices('[{"key":"a","id":"neo3-6","language":"en"},
                            {"key":"b","tcgdexId":"neo3-10","language":"en"},
                            {"key":"c","id":"neo3-2","language":"en"},
                            {"key":"d","id":"nope","language":"en"}]') as result;
reset role;
insert into checks values ('main printing price, not reverse holo',
  (select (e->>'marketPrice')::numeric from priced, jsonb_array_elements(result) e where e->>'key' = 'a') = 55
  and (select e->>'variant' from priced, jsonb_array_elements(result) e where e->>'key' = 'a') = 'holofoil');
insert into checks values ('EUR-only card has no USD planning price',
  not exists (select 1 from priced, jsonb_array_elements(result) e where e->>'key' = 'b'));
insert into checks values ('unpriced and unknown cards are absent, not zero',
  (select jsonb_array_length(result) from priced) = 1);

set local role anon;
insert into checks values ('detail shows every source and variant',
  jsonb_array_length(public.card_price_detail('{"id":"neo3-6","language":"en"}')) = 3);
reset role;

-- Master sets: set order by number, numbers like TG1 last.
set local role anon;
insert into checks values ('set cards in set order',
  (select array_agg(number) from public.set_cards((select id from public.card_sets where tcgdex_id = 'neo3')))
    = array['2', '6', '10', 'TG1']);
insert into checks values ('japanese set is its own set',
  (select array_agg(name) from public.set_cards((select id from public.card_sets where tcgdex_id = 'SV2a' and language = 'ja')))
    = array['ピカチュウ']);
reset role;

-- Buy Now ----------------------------------------------------------------------
insert into checks values ('url_encode', public.url_encode('Entei Neo #6 ピ') = 'Entei%20Neo%20%236%20%E3%83%94');

set local role anon;
create temp table links_plain as select public.buy_links('{"id":"neo3-6","language":"en"}') as l;
create temp table links_raikou as select public.buy_links('{"id":"neo3-10","language":"en"}') as l;
create temp table links_ja as select public.buy_links('{"id":"SV2a-025","language":"ja"}') as l;
reset role;
insert into checks values ('TCGplayer and eBay for a priced card',
  (select array_agg(e->>'provider') from links_plain, jsonb_array_elements(l) e) = array['tcgplayer', 'ebay']);
insert into checks values ('no TCGplayer button without a TCGplayer listing',
  (select array_agg(e->>'provider') from links_raikou, jsonb_array_elements(l) e) = array['ebay']);
insert into checks values ('links go to the card, not a homepage',
  (select e->>'url' from links_plain, jsonb_array_elements(l) e where e->>'provider' = 'tcgplayer')
    like 'https://www.tcgplayer.com/search/pokemon/product?%q=Entei%20Neo%20Revelation%206'
  and (select e->>'url' from links_plain, jsonb_array_elements(l) e where e->>'provider' = 'ebay')
    like 'https://www.ebay.com/sch/i.html?_nkw=Entei%20Neo%20Revelation%20%236%20pokemon%20card');
insert into checks values ('japanese eBay search says Japanese',
  (select e->>'url' from links_ja, jsonb_array_elements(l) e) like '%Japanese%');
insert into checks values ('no affiliate label without a program',
  not exists (select 1 from links_plain, jsonb_array_elements(l) e where (e->>'isAffiliate')::boolean));

-- Clients can't read or change affiliate programs.
set local role anon;
do $$ begin
  perform * from public.affiliate_programs; raise exception 'anon read affiliate programs';
exception when insufficient_privilege then null;
end $$;
reset role;
insert into checks values ('affiliate config is server-only', true);

-- Ranking neutrality: feed order and page search are the same with affiliate on and off.
insert into auth.users (id) values ('11111111-1111-1111-1111-111111111111'), ('22222222-2222-2222-2222-222222222222');
update public.profiles set username = 'ash' where id = '11111111-1111-1111-1111-111111111111';
update public.profiles set username = 'misty' where id = '22222222-2222-2222-2222-222222222222';
insert into public.binders (id, owner_id, title) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'A'),
  ('aaaaaaaa-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222', 'M');
insert into public.pages (id, binder_id, owner_id, title, layout, visibility, published_at, save_count, like_count) values
  ('bbbbbbbb-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Beasts', 'pocket9', 'public', now(), 5, 1),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222', 'Fire', 'pocket9', 'public', now(), 1, 9);
insert into public.slots (page_id, position, card_id, card_snapshot, state)
select p, 0, (select id from public.cards where tcgdex_id = 'neo3-6'),
       '{"id":"neo3-6","name":"Entei","setName":"Neo Revelation","number":"6","language":"en"}', 'wanted'
from unnest(array['bbbbbbbb-0000-0000-0000-000000000001'::uuid, 'bbbbbbbb-0000-0000-0000-000000000002'::uuid]) p;

create temp table before_ranking as
select array_agg(id order by ordinality) as ids from public.pages_with_card(species => 'entei') with ordinality;
insert into public.affiliate_programs (provider, enabled, link_template) values
  ('tcgplayer', true, 'https://tcgplayer.pxf.io/c/TEST/1/2?u={url_encoded}'),
  ('ebay', true, '{url}&mkcid=1&campid=TEST');
create temp table after_ranking as
select array_agg(id order by ordinality) as ids from public.pages_with_card(species => 'entei') with ordinality;
insert into checks values ('ranking unchanged with affiliate enabled',
  (select ids from before_ranking) = (select ids from after_ranking)
  and (select ids from before_ranking) = array['bbbbbbbb-0000-0000-0000-000000000001'::uuid, 'bbbbbbbb-0000-0000-0000-000000000002'::uuid]);

set local role anon;
create temp table links_affiliate as select public.buy_links('{"id":"neo3-6","language":"en"}') as l;
reset role;
insert into checks values ('tracking attached when enabled',
  (select e->>'url' from links_affiliate, jsonb_array_elements(l) e where e->>'provider' = 'tcgplayer')
    like 'https://tcgplayer.pxf.io/c/TEST/1/2?u=https%3A%2F%2Fwww.tcgplayer.com%2Fsearch%2Fpokemon%2Fproduct%3F%'
  and (select e->>'url' from links_affiliate, jsonb_array_elements(l) e where e->>'provider' = 'ebay') like '%&campid=TEST'
  and not exists (select 1 from links_affiliate, jsonb_array_elements(l) e where not (e->>'isAffiliate')::boolean));

update public.affiliate_programs set enabled = false where provider = 'tcgplayer';
set local role anon;
insert into checks values ('disabled program degrades to plain link',
  exists (select 1 from jsonb_array_elements(public.buy_links('{"id":"neo3-6","language":"en"}')) e
          where e->>'provider' = 'tcgplayer' and not (e->>'isAffiliate')::boolean
            and e->>'url' like 'https://www.tcgplayer.com/%'));
select public.record_buy_click('ebay', '{"id":"neo3-6","language":"en"}', true);
select public.record_buy_click('evil', '{"id":"neo3-6","language":"en"}', true);
reset role;
insert into checks values ('clicks counted without user ids',
  (select count(*) from public.buy_link_clicks) = 1);

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
