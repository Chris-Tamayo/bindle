-- Official set pictures (pokemon.com / pokemon-card.com copies in our bucket).
\set ON_ERROR_STOP 1
begin;

create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

select public.ingest_tcgdex_set('{"language":"en","set":{"id":"off1","name":"Official Set","cardCount":{"total":1}},
  "cards":[{"id":"off1-1","localId":"1","name":"One"}]}');

insert into checks values ('official picture stored',
  public.ingest_official_set_image('{"language":"en","set":"off1",
    "url":"https://abc.supabase.co/storage/v1/object/public/set-images/en/off1-0a1b2c3d.png",
    "source":"https://www.pokemon.com/static-assets/content-assets/cms2/img/trading-card-game/series/x/x_logo_169_en.png"}') = 1);
insert into checks values ('the same picture again changes nothing',
  public.ingest_official_set_image('{"language":"en","set":"off1",
    "url":"https://abc.supabase.co/storage/v1/object/public/set-images/en/off1-0a1b2c3d.png",
    "source":"https://www.pokemon.com/static-assets/content-assets/cms2/img/trading-card-game/series/x/x_logo_169_en.png"}') = 0);
insert into checks values ('a copy outside our bucket is refused',
  public.ingest_official_set_image('{"language":"en","set":"off1",
    "url":"https://evil.example/storage/v1/object/public/other/en/off1.png",
    "source":"https://www.pokemon.com/x.png"}') = 0);
insert into checks values ('a source that is not an official site is refused',
  public.ingest_official_set_image('{"language":"en","set":"off1",
    "url":"https://abc.supabase.co/storage/v1/object/public/set-images/en/off1-ffffffff.png",
    "source":"https://evil.example/x.png"}') = 0
  and (select official_image_url from public.card_sets where tcgdex_id = 'off1') like '%off1-0a1b2c3d.png');

set local role anon;
insert into checks values ('list_card_sets returns the official picture',
  (select official_image_url like 'https://abc.supabase.co/storage/v1/object/public/set-images/%'
   from public.list_card_sets('en') where tcgdex_id = 'off1'));
reset role;

set local role anon;
do $$ begin
  perform public.ingest_official_set_image('{"language":"en","set":"off1"}');
  raise exception 'anon could write official set pictures';
exception when insufficient_privilege then null;
end $$;
reset role;

do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'official set image checks failed: %', failed; end if;
end $$;

rollback;
