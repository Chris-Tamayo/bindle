-- Price history retention: changes only, one row a day, monthly after N days.
\set ON_ERROR_STOP 1
begin;

select public.ingest_tcgdex_set('{"language":"en","set":{"id":"neo3","name":"Neo Revelation"},
  "cards":[{"id":"neo3-6","localId":"6","name":"Entei"}]}');
create temp table card as select id from public.cards where tcgdex_id = 'neo3-6';

-- Older history: Jan 1, Jan 15, Jan 31, Feb 10 and a recent day.
insert into public.price_history (card_id, source, variant, day, market_price)
select (select id from card), 'tcgplayer', 'holofoil', d, p
from (values ('2025-01-01'::date, 10), ('2025-01-15', 11), ('2025-01-31', 12), ('2025-02-10', 13),
             (current_date - 3, 20)) v(d, p);

-- A refresh with an unchanged price writes nothing; a changed one writes today.
create temp table same as select public.ingest_card_prices('{"language":"en","set":"neo3","cards":[
  {"tcgdexId":"neo3-6","prices":[{"source":"tcgplayer","currency":"USD","variant":"holofoil","market":20}]}]}') as n;
create temp table moved as select public.ingest_card_prices('{"language":"en","set":"neo3","cards":[
  {"tcgdexId":"neo3-6","prices":[{"source":"tcgplayer","currency":"USD","variant":"holofoil","market":21}]}]}') as n;

select public.ingest_card_prices('{"language":"en","set":"neo3","cards":[
  {"tcgdexId":"neo3-6","tcgplayerIds":{"reverse-pokeball":610536,"normal":610356},"prices":[]}]}');

create temp table pruned as select public.prune_price_history(14) as n;

create temp table checks (name text, ok boolean);
insert into checks values
  ('flat price writes no history', (select n from same) = 0),
  ('moved price writes today', (select n from moved) = 1
     and exists (select 1 from public.price_history where day = current_date and market_price = 21)),
  ('prune keeps last row of each old month', (select n from pruned) = 2
     and (select array_agg(day order by day) from public.price_history where day < current_date - 14)
         = array['2025-01-31'::date, '2025-02-10'::date]),
  ('recent days kept', (select count(*) from public.price_history where day >= current_date - 14) = 2),
  ('latest still updated', (select market_price from public.latest_prices) = 21),
  ('tcgdex tcgplayer ids stored', (select provider_ids->>'tcgplayer' from public.cards where tcgdex_id = 'neo3-6') = '610356'
     and (select provider_ids->'tcgplayer_printings'->>'reverse-pokeball' from public.cards where tcgdex_id = 'neo3-6') = '610536'),
  ('snapshots no longer written', not exists (select 1 from public.price_snapshots));

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;

rollback;
