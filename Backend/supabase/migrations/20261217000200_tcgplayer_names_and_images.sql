-- TCGplayer follow-ups after the first live run (2026-12-10):
--  - Japanese names lose TCGplayer's number suffix ("Watchog - 071/086 (Poke
--    Ball Pattern)" -> "Watchog (Poke Ball Pattern)"), and the printing label
--    is also stored in cards.variant ("Poke Ball Pattern"; otherwise "normal").
--  - A product with no picture (tcgcsv imageCount 0; the CDN answers 403) has
--    no image_base, and a re-run clears an image TCGplayer has since dropped.
--  - Rarity "None" is stored as null.
-- Existing rows are fixed by re-running scripts/ingest-tcgplayer.sh ja.

-- Payload (Backend/supabase/functions/_shared/tcgplayer.ts toJapaneseSetPayload):
-- { "language": "ja", "set": { "id": "tcgplayer-24567", "name": "M7: Aura Seeker", "serie": {"name"},
--   "releaseDate", "cardCount": {"total"} },
--   "cards": [ { "id": "tcgplayer-735176", "localId": "011", "name": "Accelgor", "rarity", "image", "tcgplayerId" } ] }
create or replace function public.ingest_tcgplayer_set(payload jsonb)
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
  -- Groups with no single cards (sealed products only) are not sets.
  if jsonb_array_length(coalesce(payload->'cards', '[]'::jsonb)) = 0 then
    return 0;
  end if;

  insert into public.card_sets as s (language, tcgdex_id, name, series_name, release_date, total_cards, provider_ids, updated_at)
  values (
    lang,
    set_json->>'id',
    set_json->>'name',
    set_json->'serie'->>'name',
    nullif(set_json->>'releaseDate', '')::date,
    (set_json->'cardCount'->>'total')::integer,
    jsonb_build_object('tcgplayer', replace(set_json->>'id', 'tcgplayer-', '')::bigint),
    now()
  )
  on conflict (language, tcgdex_id) do update set
    name = excluded.name,
    series_name = coalesce(excluded.series_name, s.series_name),
    release_date = coalesce(excluded.release_date, s.release_date),
    total_cards = excluded.total_cards,
    provider_ids = s.provider_ids || excluded.provider_ids,
    updated_at = now()
  returning s.id into set_uuid;

  with incoming as (
    select c->>'id' as tcgdex_id, coalesce(c->>'localId', '') as number, c->>'name' as name,
           nullif(c->>'rarity', '') as rarity, nullif(c->>'image', '') as image_base,
           coalesce(nullif(c->>'variant', ''), 'normal') as variant,
           (c->>'tcgplayerId')::bigint as tcgplayer_id
    from jsonb_array_elements(payload->'cards') as c
    where coalesce(c->>'id', '') <> '' and coalesce(c->>'name', '') <> ''
  ), written as (
    insert into public.cards as k (language, tcgdex_id, set_id, name, number, sort_number, variant, rarity, image_base, provider_ids, updated_at)
    select distinct on (i.tcgdex_id) lang, i.tcgdex_id, set_uuid, i.name, i.number, public.card_sort_number(i.number), i.variant, i.rarity, i.image_base,
           jsonb_build_object('tcgplayer', i.tcgplayer_id), now()
    from incoming i
    order by i.tcgdex_id
    on conflict (language, tcgdex_id) do update set
      set_id = excluded.set_id,
      name = excluded.name,
      number = excluded.number,
      sort_number = excluded.sort_number,
      variant = excluded.variant,
      rarity = excluded.rarity,
      -- TCGplayer is the only source for these cards, so its image (or lack of one) wins.
      image_base = excluded.image_base,
      provider_ids = k.provider_ids || excluded.provider_ids,
      updated_at = now()
    returning 1
  )
  select count(*) into upserted from written;

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgplayer', lang, set_json->>'id', upserted);

  return upserted;
end;
$$;

revoke all on function public.ingest_tcgplayer_set(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_tcgplayer_set(jsonb) to service_role;
