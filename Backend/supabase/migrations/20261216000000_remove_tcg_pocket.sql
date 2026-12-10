-- Remove Pokémon TCG Pocket cards (PRD: the catalog is physical cards only).
-- TCGdex lists the TCG Pocket phone game as series `tcgp` next to the printed
-- sets, so the first import loaded ~2,480 cards that were never printed
-- (sets P-A, A1 ... B2a, e.g. Entei ex, Secluded Springs #087). The ingestion
-- job now skips them; this migration deletes what is already stored and makes
-- the database refuse them too. On 2026-12-10 no slot, price or click row
-- referenced these cards; any that do are kept as card_snapshot (set null).

create or replace function public.is_digital_only_set(serie_id text, serie_name text)
returns boolean
language sql
immutable
parallel safe
set search_path = ''
as $$
  select coalesce(serie_id = 'tcgp', false)
      or coalesce(serie_name ilike '%TCG Pocket%', false)
$$;

create or replace function public.ingest_tcgdex_set(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  lang text := payload->>'language';
  set_json jsonb := payload->'set';
  set_uuid uuid;
  upserted integer;
begin
  if lang not in ('en', 'ja') then
    raise exception 'unsupported language %', lang;
  end if;
  if coalesce(set_json->>'id', '') = '' or coalesce(set_json->>'name', '') = '' then
    raise exception 'set id and name are required';
  end if;
  -- Digital-only sets are never stored, whatever the caller sends.
  if public.is_digital_only_set(set_json->'serie'->>'id', set_json->'serie'->>'name') then
    return 0;
  end if;

  insert into public.card_sets as s (language, tcgdex_id, name, series_name, release_date, total_cards, official_cards, provider_ids, updated_at)
  values (
    lang,
    set_json->>'id',
    set_json->>'name',
    set_json->'serie'->>'name',
    nullif(set_json->>'releaseDate', '')::date,
    (set_json->'cardCount'->>'total')::integer,
    (set_json->'cardCount'->>'official')::integer,
    jsonb_build_object('tcgdex', set_json->>'id'),
    now()
  )
  on conflict (language, tcgdex_id) do update set
    name = excluded.name,
    series_name = excluded.series_name,
    release_date = excluded.release_date,
    total_cards = excluded.total_cards,
    official_cards = excluded.official_cards,
    updated_at = now()
  returning s.id into set_uuid;

  with incoming as (
    select c->>'id' as tcgdex_id, c->>'localId' as number, c->>'name' as name, nullif(c->>'image', '') as image_base
    from jsonb_array_elements(coalesce(payload->'cards', '[]'::jsonb)) as c
    where coalesce(c->>'id', '') <> '' and coalesce(c->>'name', '') <> ''
  ), written as (
    insert into public.cards as k (language, tcgdex_id, set_id, name, number, sort_number, image_base, provider_ids, updated_at)
    select lang, i.tcgdex_id, set_uuid, i.name, coalesce(i.number, ''), public.card_sort_number(i.number), i.image_base,
           jsonb_build_object('tcgdex', i.tcgdex_id), now()
    from incoming i
    on conflict (language, tcgdex_id) do update set
      set_id = excluded.set_id,
      name = excluded.name,
      number = excluded.number,
      sort_number = excluded.sort_number,
      image_base = coalesce(excluded.image_base, k.image_base),
      updated_at = now()
    returning 1
  )
  select count(*) into upserted from written;

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgdex', lang, set_json->>'id', upserted);

  return upserted;
end;
$$;

revoke all on function public.ingest_tcgdex_set(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_tcgdex_set(jsonb) to service_role;

delete from public.card_sets
where public.is_digital_only_set(null, series_name);
