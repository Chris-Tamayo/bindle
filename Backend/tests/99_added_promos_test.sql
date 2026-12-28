-- Promos added by hand sit next to imported cards without the imports
-- counting them, replacing them or lending them pictures; Classic is a set.
\set ON_ERROR_STOP 1
begin;

create function pg_temp.import() returns void language sql as $$
  select public.ingest_tcgplayer_set('{
    "language": "ja",
    "set": {"id": "tcgplayer-99201", "name": "ZZ-P: Added Test", "releaseDate": "2024-01-01", "cardCount": {"total": 2}},
    "cards": [
      {"id": "tcgplayer-9920101", "localId": "", "name": "No.1 Trainer (2001)", "tcgplayerId": 9920101, "sortOrder": 1},
      {"id": "tcgplayer-9920102", "localId": "002", "name": "Pikachu", "tcgplayerId": 9920102,
       "image": "https://tcgplayer-cdn.tcgplayer.com/product/9920102"}]}'::jsonb);
$$;
select pg_temp.import();

insert into public.card_facts (language, tcgdex_id, artist, rarity, name_ja, picture) values
  ('ja', 'cardcorpus-test-1', 'Test Artist', 'Promo', 'No.1トレーナー', repeat('c', 32)),
  ('ja', 'cardcorpus-test-2', 'Test Artist', 'Promo', 'No.1トレーナー', null);
insert into public.cards (language, tcgdex_id, set_id, name, number, sort_number, variant)
select 'ja', v.id, s.id, v.name, '', 20001, 'normal'
from public.card_sets s, (values ('cardcorpus-test-1', 'No.1 Trainer (1999)'), ('cardcorpus-test-2', 'No.1 Trainer (2000)')) v(id, name)
where s.tcgdex_id = 'tcgplayer-99201';
update public.card_sets set total_cards = total_cards where tcgdex_id = 'tcgplayer-99201';

create temp table checks (name text, ok boolean);
create function pg_temp.check_all(pass text) returns void language sql as $$
  insert into checks
  select pass || ': the set counts the added cards', total_cards = 4 from public.card_sets where tcgdex_id = 'tcgplayer-99201'
  union all select pass || ': coverage counts only imported cards', v.our_cards = 2 and v.upstream_listed = 2 and v.missing_image = 1
    from public.set_coverage v join public.card_sets s on s.id = v.set_id where s.tcgdex_id = 'tcgplayer-99201'
  union all select pass || ': an added card has its artist, rarity and picture',
      artist = 'Test Artist' and rarity = 'Promo' and image_base like '%/' || repeat('c', 32) and image_source = 'cardcorpus'
    from public.cards where tcgdex_id = 'cardcorpus-test-1'
  union all select pass || ': same-name cards share no picture', count(*) = 2 and bool_and(image_base is null)
    from public.cards where tcgdex_id in ('cardcorpus-test-2', 'tcgplayer-9920101')
  union all select pass || ': nothing is marked a duplicate', bool_and(c.duplicate_of is null)
    from public.cards c join public.card_sets s on s.id = c.set_id where s.tcgdex_id = 'tcgplayer-99201';
$$;
select public.refresh_set_coverage(id) from public.card_sets where tcgdex_id = 'tcgplayer-99201';
select pg_temp.check_all('added');
select pg_temp.import();
select pg_temp.check_all('next import');

select public.ingest_tcgplayer_extras('{
  "language": "en", "group": 23323, "exclude": [],
  "set": {"id": "tcgplayer-23323", "name": "Trading Card Game Classic", "releaseDate": "2023-11-17"},
  "cards": [{"id": "tcgplayer-527883", "localId": "001", "name": "Bulbasaur", "tcgplayerId": 527883}]}'::jsonb);

insert into checks
  select 'Classic gets its series, date and artists', s.series_name = 'Scarlet & Violet' and s.release_date = '2023-11-17'
      and s.total_cards = 1 and c.artist = 'Mitsuhiro Arita'
    from public.card_sets s join public.cards c on c.set_id = s.id where s.tcgdex_id = 'tcgplayer-23323'
  union all select 'found by search', exists (select 1 from public.search_cards('no.1 trainer 1999', 'ja') where tcgdex_id = 'cardcorpus-test-1');

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
  if (select count(*) from checks) <> 12 then raise exception 'expected 12 checks'; end if;
end $$;
rollback;
