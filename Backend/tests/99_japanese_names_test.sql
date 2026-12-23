-- Japanese names: the table matches Backend/catalog/japanese-names.csv, cards
-- get their name on import, and search finds them by it.
-- Run from the repository root.
\set ON_ERROR_STOP 1
begin;

create temp table listed (name text, name_ja text, source text);
\copy listed from 'Backend/catalog/japanese-names.csv' with (format csv, header match)

select from public.ingest_tcgplayer_set('{
  "language": "ja",
  "set": {"id": "tcgplayer-99001", "name": "XX9: Name Test", "releaseDate": "2024-01-01"},
  "cards": [
    {"id": "tcgplayer-9900101", "localId": "006", "name": "Charizard ex (Mirror Holofoil)", "tcgplayerId": 9900101},
    {"id": "tcgplayer-9900102", "localId": "007", "name": "Iono''s Bellibolt ex", "tcgplayerId": 9900102},
    {"id": "tcgplayer-9900103", "localId": "008", "name": "Alolan Exeggutor", "tcgplayerId": 9900103},
    {"id": "tcgplayer-9900104", "localId": "009", "name": "Made Up Card", "tcgplayerId": 9900104}]}'::jsonb);
select from public.ingest_tcgdex_set('{
  "language": "en",
  "set": {"id": "jn-en", "name": "Name Test English", "releaseDate": "2024-01-01"},
  "cards": [{"id": "jn-en-1", "localId": "1", "name": "Pikachu"}]}'::jsonb);

create function pg_temp.finds(q text, wanted text) returns boolean language sql as
  $$ select exists (select 1 from public.search_cards(q, 'ja') where tcgdex_id = wanted) $$;

create temp table checks (name text, ok boolean);
insert into checks values
  ('table matches the file', not exists (
     (select * from listed except select name, name_ja, source from public.japanese_names)
     union all (select name, name_ja, source from public.japanese_names except select * from listed))),
  ('printing note ignored', (select name_ja from public.cards where tcgdex_id = 'tcgplayer-9900101') = 'リザードンex'),
  ('unknown name stays empty', (select name_ja is null and search_text is not null from public.cards where tcgdex_id = 'tcgplayer-9900104')),
  ('english card has none', (select name_ja is null from public.cards where tcgdex_id = 'jn-en-1')),
  ('japanese name and number', pg_temp.finds('リザードンex 006', 'tcgplayer-9900101')),
  ('start of a japanese name', pg_temp.finds('リザ xx9', 'tcgplayer-9900101')),
  ('english name still works', pg_temp.finds('charizard xx9 006', 'tcgplayer-9900101')),
  ('pokemon without its owner', pg_temp.finds('ハラバリー xx9', 'tcgplayer-9900102')),
  ('form with a space', pg_temp.finds('アローラ ナッシー xx9', 'tcgplayer-9900103')),
  ('form without a space', pg_temp.finds('アローラナッシー xx9', 'tcgplayer-9900103')),
  ('exact japanese name scores as exact',
     (select score from public.search_cards('リザードンex', 'ja') where tcgdex_id = 'tcgplayer-9900101') = 3),
  ('search returns the japanese name',
     (select name_ja from public.search_cards('リザードンex 006', 'ja') where tcgdex_id = 'tcgplayer-9900101') = 'リザードンex'),
  ('list is not readable by the app', not has_table_privilege('anon', 'public.japanese_names', 'select'));

insert into checks values ('set list has the printed size', (select count(*) from public.list_card_sets('en') where official_cards is null and tcgdex_id = 'jn-en') = 1);
update public.card_sets set name = 'XX8: Renamed' where tcgdex_id = 'tcgplayer-99001';
insert into checks values ('set rename keeps the japanese name', pg_temp.finds('リザードンex xx8', 'tcgplayer-9900101'));

select name, ok from checks order by ok, name;
do $$
declare failed text;
begin
  select string_agg(name, ', ') into failed from checks where ok is not true;
  if failed is not null then raise exception 'FAILED: %', failed; end if;
end $$;

rollback;
