-- Card printings for master-set tiers (PRD v1.4 B): the price job records
-- printings, set_cards returns them, and a printing gets only its own price.
\set ON_ERROR_STOP 1
begin;

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

select public.ingest_tcgdex_set('{"language":"en","set":{"id":"sv08","name":"Surging Sparks","cardCount":{"total":3}},
  "cards":[{"id":"sv08-1","localId":"1","name":"Exeggcute"},{"id":"sv08-2","localId":"2","name":"Exeggutor"},
           {"id":"sv08-3","localId":"3","name":"Durant"}]}');

select public.ingest_card_prices('{"language":"en","set":"sv08","cards":[
  {"tcgdexId":"sv08-1","variants":["reverse","normal"],"prices":[
    {"source":"tcgplayer","currency":"USD","variant":"normal","market":0.1},
    {"source":"tcgplayer","currency":"USD","variant":"reverse-holofoil","market":0.4}]},
  {"tcgdexId":"sv08-2","variants":["holo","reverse-pokeball"],"prices":[
    {"source":"tcgplayer","currency":"USD","variant":"holofoil","market":2}]},
  {"tcgdexId":"sv08-3","prices":[]}]}');

insert into checks values ('printings stored sorted',
  (select variants from public.cards where tcgdex_id = 'sv08-1') = array['normal', 'reverse']);
insert into checks values ('no printing data stays empty',
  (select variants from public.cards where tcgdex_id = 'sv08-3') = '{}');

-- A later run without printings keeps the known ones.
select public.ingest_card_prices('{"language":"en","set":"sv08","cards":[{"tcgdexId":"sv08-1","prices":[]}]}');
insert into checks values ('missing printings keep the old ones',
  (select variants from public.cards where tcgdex_id = 'sv08-1') = array['normal', 'reverse']);

insert into checks values ('provider names map to printings',
  public.price_printing('reverse-holofoil') = 'reverse' and public.price_printing('holofoil') = 'holo'
  and public.price_printing('1stEditionHolofoil') = 'first-edition' and public.price_printing('normal') = 'normal'
  and public.price_printing('unlimitedHolofoil') = 'holo');

set local role anon;
create temp table set_rows as
select * from public.set_cards((select id from public.card_sets where tcgdex_id = 'sv08'));
create temp table priced as
select public.card_prices('[{"key":"a","tcgdexId":"sv08-1","language":"en"},
                            {"key":"b","tcgdexId":"sv08-1","language":"en","variant":"reverse"},
                            {"key":"c","tcgdexId":"sv08-2","language":"en","variant":"reverse-pokeball"},
                            {"key":"d","tcgdexId":"sv08-2","language":"en","variant":"holo"}]') as result;
reset role;

insert into checks values ('set_cards returns printings in set order',
  (select array_agg(variants::text order by number) from set_rows) = array['{normal,reverse}', '{holo,reverse-pokeball}', '{}']);
insert into checks values ('no printing asked: main printing price',
  (select (e->>'marketPrice')::numeric from priced, jsonb_array_elements(result) e where e->>'key' = 'a') = 0.1);
insert into checks values ('reverse holo slot gets the reverse price',
  (select (e->>'marketPrice')::numeric from priced, jsonb_array_elements(result) e where e->>'key' = 'b') = 0.4);
insert into checks values ('Poke Ball reverse has no price, never a substitute',
  not exists (select 1 from priced, jsonb_array_elements(result) e where e->>'key' = 'c'));
insert into checks values ('holo printing priced',
  (select (e->>'marketPrice')::numeric from priced, jsonb_array_elements(result) e where e->>'key' = 'd') = 2);

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;
rollback;
