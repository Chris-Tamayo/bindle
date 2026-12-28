-- Card facts fill what the imports leave empty, and survive the next import.
\set ON_ERROR_STOP 1
begin;

insert into public.card_facts (language, tcgdex_id, artist, rarity, name_ja, picture) values
  ('ja', 'tcgplayer-9910101', 'Test Artist', 'Promo', 'テストの名前', repeat('a', 32)),
  ('ja', 'tcgplayer-9910102', 'Test Artist', 'Promo', 'ちがう名前', repeat('b', 32)),
  ('en', 'cf-en-1', 'Test Artist', 'Classic Collection', null, null);
insert into public.card_facts (language, tcgdex_id, picture, dead_image) values
  ('ja', 'tcgplayer-9910104', repeat('d', 32), 'https://tcgplayer-cdn.tcgplayer.com/product/9910104'),
  ('ja', 'tcgplayer-9910105', repeat('e', 32), 'https://tcgplayer-cdn.tcgplayer.com/product/1');

create function pg_temp.import() returns void language sql as $$
  select public.ingest_tcgplayer_set('{
    "language": "ja",
    "set": {"id": "tcgplayer-99101", "name": "YY1: Facts Test", "releaseDate": "2024-01-01"},
    "cards": [
      {"id": "tcgplayer-9910101", "localId": "001", "name": "Made Up Card", "tcgplayerId": 9910101},
      {"id": "tcgplayer-9910102", "localId": "002", "name": "Pikachu", "rarity": "Common", "tcgplayerId": 9910102,
       "image": "https://tcgplayer-cdn.tcgplayer.com/product/9910102"},
      {"id": "tcgplayer-9910103", "localId": "003", "name": "Another Made Up Card", "tcgplayerId": 9910103},
      {"id": "tcgplayer-9910104", "localId": "004", "name": "Dead Picture", "tcgplayerId": 9910104,
       "image": "https://tcgplayer-cdn.tcgplayer.com/product/9910104"},
      {"id": "tcgplayer-9910105", "localId": "005", "name": "Fixed Picture", "tcgplayerId": 9910105,
       "image": "https://tcgplayer-cdn.tcgplayer.com/product/9910105"}]}'::jsonb);
  select public.ingest_tcgdex_set('{
    "language": "en",
    "set": {"id": "cf-en", "name": "Facts Test English", "releaseDate": "2024-01-01"},
    "cards": [{"id": "cf-en-1", "localId": "1", "name": "Pikachu"}]}'::jsonb);
$$;

create temp table checks (name text, ok boolean);
create function pg_temp.check_all(pass text) returns void language sql as $$
  insert into checks
  select pass || ': gaps are filled', artist = 'Test Artist' and rarity = 'Promo' and name_ja = 'テストの名前'
      and image_base = 'https://img.cardcorpus.com/s1/' || repeat('a', 32) and image_source = 'cardcorpus'
    from public.cards where tcgdex_id = 'tcgplayer-9910101'
  union all select pass || ': the import wins', artist = 'Test Artist' and rarity = 'Common' and name_ja = 'ピカチュウ'
      and image_base = 'https://tcgplayer-cdn.tcgplayer.com/product/9910102' and image_source = 'tcgplayer'
    from public.cards where tcgdex_id = 'tcgplayer-9910102'
  union all select pass || ': a card without facts stays empty', artist is null and rarity is null and name_ja is null and image_base is null
    from public.cards where tcgdex_id = 'tcgplayer-9910103'
  union all select pass || ': a dead picture is replaced', image_base = 'https://img.cardcorpus.com/s1/' || repeat('d', 32) and image_source = 'cardcorpus'
    from public.cards where tcgdex_id = 'tcgplayer-9910104'
  union all select pass || ': another address than the dead one wins', image_base = 'https://tcgplayer-cdn.tcgplayer.com/product/9910105'
    from public.cards where tcgdex_id = 'tcgplayer-9910105'
  union all select pass || ': english card', artist = 'Test Artist' and rarity = 'Classic Collection' and name_ja is null
    from public.cards where tcgdex_id = 'cf-en-1';
$$;
select pg_temp.import();
select pg_temp.check_all('first import');
select pg_temp.import();
update public.cards set rarity = 'None' where tcgdex_id = 'cf-en-1';
select pg_temp.check_all('next import');
insert into checks values
  ('found by the filled Japanese name', exists (select 1 from public.search_cards('テストの名前', 'ja') where tcgdex_id = 'tcgplayer-9910101'));

update public.card_facts set artist = 'Corrected', rarity = 'Rare', name_ja = 'なおした名前', picture = null where tcgdex_id = 'tcgplayer-9910101';
insert into public.card_facts (language, tcgdex_id, artist) values ('ja', 'tcgplayer-9910103', 'Late Artist');
insert into checks
  select 'a correction reaches the card', artist = 'Corrected' and rarity = 'Rare' and name_ja = 'なおした名前' and image_base is null and image_source is null
    from public.cards where tcgdex_id = 'tcgplayer-9910101'
  union all select 'a late fact reaches the card', artist = 'Late Artist' from public.cards where tcgdex_id = 'tcgplayer-9910103'
  union all select 'facts are not readable by the app', not has_table_privilege('anon', 'public.card_facts', 'select');

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
  if (select count(*) from checks) <> 16 then raise exception 'expected 16 checks'; end if;
end $$;
rollback;
