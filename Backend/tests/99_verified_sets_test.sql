-- Backend/catalog/verified-sets.csv and public.verified_sets hold the same facts,
-- they win over an import, and they can't be changed. Run from the repository root.
\set ON_ERROR_STOP 1
begin;

create temp table listed (set_id text primary key, language text, set_name text, series text, series_source text);
\copy listed from 'Backend/catalog/verified-sets.csv' with (format csv, header match)

do $$
declare
  wrong text;
begin
  select string_agg(coalesce(l.set_id, v.tcgdex_id), ', ') into wrong
  from (select * from listed where series is not null) l
  full join public.verified_sets v on v.tcgdex_id = l.set_id
  where (l.language, l.series) is distinct from (v.language, v.series_name);
  if wrong is not null then
    raise exception 'file and table differ: %', wrong;
  end if;
  if exists (select from listed where (series is null) <> (series_source is null)) then
    raise exception 'every series needs its source';
  end if;
end $$;

-- An import can't undo a verified series, but still sets the others.
select public.ingest_tcgplayer_set(jsonb_build_object(
  'language', 'ja', 'set', jsonb_build_object('id', id, 'name', 'Test', 'serie', jsonb_build_object('name', 'Wrong')),
  'cards', jsonb_build_array(jsonb_build_object('id', id || '-1', 'localId', '1', 'name', 'Mew'))))
from unnest(array['tcgplayer-24124', 'tcgplayer-99999991']) id;
do $$
begin
  if (select series_name from public.card_sets where tcgdex_id = 'tcgplayer-24124') <> 'EX' then
    raise exception 'an import replaced a verified series';
  end if;
  if (select series_name from public.card_sets where tcgdex_id = 'tcgplayer-99999991') <> 'Wrong' then
    raise exception 'a set that is not listed lost its series';
  end if;

  begin
    update public.verified_sets set series_name = 'Wrong' where tcgdex_id = 'tcgplayer-24124';
    raise exception 'changed' using errcode = 'ZZ001';
  exception when raise_exception then null;
  end;
  begin
    delete from public.verified_sets where tcgdex_id = 'tcgplayer-24124';
    raise exception 'deleted' using errcode = 'ZZ001';
  exception when raise_exception then null;
  end;
  update public.verified_sets set release_date = '2003-10-24' where tcgdex_id = 'tcgplayer-24124';
end $$;

rollback;
