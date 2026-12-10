-- Set pictures for the set pickers: TCGdex logos and symbols, and a cover
-- card for every set (the most valuable card, else the first).
\set ON_ERROR_STOP 1
begin;

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

select public.ingest_tcgdex_set('{"language":"en","set":{"id":"img1","name":"Picture Set","cardCount":{"total":3}},
  "cards":[{"id":"img1-1","localId":"1","name":"First","image":"https://assets.tcgdex.net/en/sv/img1/1"},
           {"id":"img1-2","localId":"2","name":"Chase","image":"https://assets.tcgdex.net/en/sv/img1/2"},
           {"id":"img1-3","localId":"3","name":"No Picture"}]}');
select public.ingest_tcgdex_set('{"language":"en","set":{"id":"img2","name":"Unpriced Set","cardCount":{"total":2}},
  "cards":[{"id":"img2-10","localId":"10","name":"Ten","image":"https://assets.tcgdex.net/en/sv/img2/10"},
           {"id":"img2-2","localId":"2","name":"Two","image":"https://assets.tcgdex.net/en/sv/img2/2"}]}');

select public.ingest_card_prices('{"language":"en","set":"img1","cards":[
  {"tcgdexId":"img1-1","prices":[{"source":"tcgplayer","currency":"USD","variant":"normal","market":0.5}]},
  {"tcgdexId":"img1-2","prices":[{"source":"tcgplayer","currency":"USD","variant":"holofoil","market":120}]},
  {"tcgdexId":"img1-3","prices":[{"source":"tcgplayer","currency":"USD","variant":"holofoil","market":999}]}]}');

insert into checks values ('set images stored',
  public.ingest_set_images('{"language":"en","set":"img1","logo":"https://assets.tcgdex.net/en/sv/img1/logo",
    "symbol":"https://assets.tcgdex.net/univ/sv/img1/symbol"}') = 1);
insert into checks values ('other hosts are ignored',
  public.ingest_set_images('{"language":"en","set":"img1","logo":"https://evil.example/logo"}') = 0
  and (select logo_url from public.card_sets where tcgdex_id = 'img1') = 'https://assets.tcgdex.net/en/sv/img1/logo');
insert into checks values ('a missing logo keeps the old one',
  public.ingest_set_images('{"language":"en","set":"img1"}') = 0);

select public.refresh_set_covers();
insert into checks values ('cover is the most valuable card with a picture',
  (select cover_image from public.card_sets where tcgdex_id = 'img1') = 'https://assets.tcgdex.net/en/sv/img1/2');
insert into checks values ('unpriced set covers with its first card',
  (select cover_image from public.card_sets where tcgdex_id = 'img2') = 'https://assets.tcgdex.net/en/sv/img2/2');

set local role anon;
insert into checks values ('list_card_sets returns pictures',
  (select logo_url = 'https://assets.tcgdex.net/en/sv/img1/logo' and symbol_url like '%/symbol' and cover_image like '%/img1/2'
   from public.list_card_sets('en') where tcgdex_id = 'img1'));
reset role;

set local role anon;
do $$ begin
  perform public.ingest_set_images('{"language":"en","set":"img1"}');
  raise exception 'anon could write set images';
exception when insufficient_privilege then null;
end $$;
reset role;

do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'set image checks failed: %', failed; end if;
end $$;

rollback;
