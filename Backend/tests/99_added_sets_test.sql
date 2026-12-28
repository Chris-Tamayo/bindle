-- Added reprint sets keep their own links, get prices through them, and come
-- after the original cards in search.
\set ON_ERROR_STOP 1
begin;

insert into public.card_sets (language, tcgdex_id, name, series_name, release_date, total_cards) values
  ('en', 'zz-original', 'ZZ Original', 'ZZ', '2020-01-01', 3),
  ('en', 'cardcorpus-zz-pack', 'ZZ Prize Pack', 'Play! Pokémon Prize Packs', '2024-01-01', 0),
  ('en', 'cardcorpus-zz-pack-2', 'ZZ Prize Pack 2', 'Play! Pokémon Prize Packs', '2025-01-01', 0);
insert into public.cards (language, tcgdex_id, set_id, name, number, variant, provider_ids)
select 'en', v.id, s.id, v.name, v.number, 'normal', v.links::jsonb
from (values
  ('zz-original', 'zz-original-1', 'Zzyzxmon', '001', '{}'),
  ('zz-original', 'zz-original-2', 'Zzyzxchu', '002', '{}'),
  ('zz-original', 'zz-original-3', 'Zzyzxsaur', '003', '{}'),
  ('cardcorpus-zz-pack', 'cardcorpus-zz-pack-1', 'Zzyzxmon', '001', '{"tcgplayer": 99301}'),
  ('cardcorpus-zz-pack', 'cardcorpus-zz-pack-2', 'Zzyzxchu', '002', '{"tcgplayer": 99302}'),
  ('cardcorpus-zz-pack', 'cardcorpus-zz-pack-3', 'Zzyzxsaur', '003', '{}'),
  ('cardcorpus-zz-pack-2', 'cardcorpus-zz-pack-2-1', 'Zzyzxmon', '001', '{"tcgplayer": 99301}')
) v(set_id, id, name, number, links)
join public.card_sets s on s.tcgdex_id = v.set_id;

-- The original set's own group, then the reprints' group.
select public.fill_card_images('{"group": 1, "products": [
  {"productId": 99401, "name": "Zzyzxmon", "number": "001", "image": "https://tcgplayer-cdn.tcgplayer.com/product/99401"},
  {"productId": 99402, "name": "Zzyzxchu", "number": "002", "image": "https://tcgplayer-cdn.tcgplayer.com/product/99402"},
  {"productId": 99403, "name": "Zzyzxsaur", "number": "003", "image": "https://tcgplayer-cdn.tcgplayer.com/product/99403"}]}'::jsonb);
select public.fill_card_images('{"group": 2, "products": [
  {"productId": 99301, "name": "Zzyzxmon", "number": "001", "reprint": true},
  {"productId": 99302, "name": "Zzyzxchu", "number": "002", "reprint": true}]}'::jsonb);
select public.ingest_linked_prices('{"language": "en", "set": "tcgplayer-99300", "cards": [
  {"tcgdexId": "tcgplayer-99301", "prices": [{"source": "tcgplayer", "currency": "USD", "variant": "normal", "market": 2.5}]},
  {"tcgdexId": "tcgplayer-99399", "prices": [{"source": "tcgplayer", "currency": "USD", "variant": "normal", "market": 9}]}]}'::jsonb);
select public.ingest_linked_prices('{"language": "en", "cards": []}'::jsonb);

create temp table checks as
  select 'the original gets its own link and picture' as name,
         provider_ids->>'tcgplayer' = '99401' and image_base like '%/99401' as ok
    from public.cards where tcgdex_id = 'zz-original-1'
  union all select 'a reprint keeps its link',
         provider_ids = '{"tcgplayer": 99301}'::jsonb from public.cards where tcgdex_id = 'cardcorpus-zz-pack-1'
  union all select 'a reprint without a link gets none from its name',
         provider_ids = '{}'::jsonb and image_base is null from public.cards where tcgdex_id = 'cardcorpus-zz-pack-3'
  union all select 'one product prices every card that has it',
         array_agg(k.tcgdex_id order by k.tcgdex_id) = '{cardcorpus-zz-pack-1,cardcorpus-zz-pack-2-1}' and min(p.market_price) = 2.5
    from public.latest_prices p join public.cards k on k.id = p.card_id where k.name like 'Zzyzx%'
  union all select 'the original comes first in search, then the newest reprint',
         array_agg(tcgdex_id order by n) = '{zz-original-1,cardcorpus-zz-pack-2-1,cardcorpus-zz-pack-1}'
    from public.search_cards('zzyzxmon', 'en') with ordinality r(id, tcgdex_id, name, name_ja, number, language, rarity, image_base, set_id, set_name, release_date, score, n) where score = 3;

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
  if (select count(*) from checks) <> 5 then raise exception 'expected 5 checks'; end if;
end $$;
rollback;
