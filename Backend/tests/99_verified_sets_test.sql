-- Backend/catalog/verified-sets.csv and public.verified_sets hold the same facts,
-- they win over an import, and they can't be changed. Run from the repository root.
\set ON_ERROR_STOP 1
begin;

create temp table listed (set_id text primary key, language text, set_name text, series text, series_source text,
  release_date text, date_precision text, date_source text, date_note text);
\copy listed from 'Backend/catalog/verified-sets.csv' with (format csv, header match)

do $$
declare
  wrong text;
begin
  select string_agg(coalesce(l.set_id, v.tcgdex_id), ', ') into wrong
  from listed l
  full join public.verified_sets v on v.tcgdex_id = l.set_id
  -- The file writes a month as 2004-09 and a year as 1999.
  where (l.language, l.series, left(l.release_date || '-01-01', 10)::date, l.date_precision)
        is distinct from (v.language, v.series_name, v.release_date, v.date_precision);
  if wrong is not null then
    raise exception 'file and table differ: %', wrong;
  end if;
  if exists (select from listed where (series is null) <> (series_source is null)) then
    raise exception 'every series needs its source';
  end if;
  if exists (select from listed where (release_date is null) <> (date_source is null)
             or length(release_date) <> case date_precision when 'day' then 10 when 'month' then 7 when 'year' then 4 end) then
    raise exception 'every date needs its source, written as exactly as it is known';
  end if;
end $$;

-- An import can't undo a verified series or date, but still sets the others.
select public.ingest_tcgplayer_set(jsonb_build_object(
  'language', 'ja', 'set', jsonb_build_object('id', id, 'name', 'Test', 'releaseDate', '2020-02-02', 'serie', jsonb_build_object('name', 'Wrong')),
  'cards', jsonb_build_array(jsonb_build_object('id', id || '-1', 'localId', '1', 'name', 'Mew'))))
from unnest(array['tcgplayer-24124', 'tcgplayer-24197', 'tcgplayer-99999991']) id;
do $$
begin
  if (select series_name from public.card_sets where tcgdex_id = 'tcgplayer-24124') <> 'EX' then
    raise exception 'an import replaced a verified series';
  end if;
  if (select string_agg(concat_ws(' ', release_date, coalesce(release_date_precision, 'unchecked')), ', ' order by tcgdex_id)
      from public.card_sets where tcgdex_id in ('tcgplayer-24124', 'tcgplayer-24197', 'tcgplayer-99999991'))
     <> '2003-10-24 day, 1999-01-01 year, 2020-02-02 unchecked' then
    raise exception 'an import replaced a verified date or its precision';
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
  begin
    update public.verified_sets set release_date = '2003-10-25' where tcgdex_id = 'tcgplayer-24124';
    raise exception 'changed' using errcode = 'ZZ001';
  exception when raise_exception then null;
  end;
  -- A year can become an exact day, once.
  update public.verified_sets set release_date = '1999-11-12', date_precision = 'day' where tcgdex_id = 'tcgplayer-24197';
  begin
    update public.verified_sets set release_date = '1999-01-01', date_precision = 'year' where tcgdex_id = 'tcgplayer-24197';
    raise exception 'made vague' using errcode = 'ZZ001';
  exception when raise_exception then null;
  end;
end $$;

rollback;
