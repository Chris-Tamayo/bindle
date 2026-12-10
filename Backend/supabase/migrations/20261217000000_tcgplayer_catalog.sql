-- TCGplayer (through tcgcsv.com) as a second catalog source (Docs/providers.md).
--  1. English: fill images TCGdex doesn't have (Trainer Gallery, Shiny Vault,
--     McDonald's, MEP promos, trainer kits...). `fill_card_images` matches a
--     TCGplayer group's products to our cards by printed number and name.
--  2. Japanese: `ingest_tcgplayer_set` loads TCGplayer's Japanese catalog,
--     which has English card and set names, images and USD prices.
-- cards.image_base holds either a TCGdex base (".../en/swsh/swsh9/022") or a
-- TCGplayer product base (".../product/735176"); the app picks the size suffix.

-- "TG01" -> "TG1", "001" -> "1", "SV001" -> "SV1", "sv-p" -> "SV-P".
create or replace function public.card_number_key(number text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select regexp_replace(upper(trim(coalesce(number, ''))), '(^|[^0-9])0+([0-9])', '\1\2', 'g')
$$;

-- Name for cross-source matching: "Basic Grass Energy" = "Grass Energy",
-- "Professor's Research (Professor Sada)" = "Professors Research".
create or replace function public.card_name_key(name text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select replace(
           regexp_replace(public.normalize_search_text(regexp_replace(coalesce(name, ''), '\s*[\(\[].*$', '')), '^basic ', ''),
           ' ', '')
$$;

create index if not exists cards_number_key on public.cards (language, public.card_number_key(number));

-- Payload: { "group": 17674, "products": [ { "productId", "name", "number", "image" } ] }
-- Fills image_base for English cards that have none. A group is matched to the
-- set(s) where most of its products line up by number and name, so a common
-- name + number pair ("Pikachu 25") never pulls an image from the wrong set.
-- Returns how many cards got an image.
create or replace function public.fill_card_images(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  filled integer;
begin
  with products as (
    select (p->>'productId')::bigint as product_id,
           public.card_name_key(p->>'name') as name_key,
           public.card_number_key(p->>'number') as number_key,
           nullif(p->>'image', '') as image
    from jsonb_array_elements(coalesce(payload->'products', '[]'::jsonb)) p
    where coalesce(p->>'number', '') <> '' and coalesce(p->>'name', '') <> ''
  ), matches as (
    select c.id as card_id, c.set_id, c.image_base, p.product_id, p.image,
           (public.card_name_key(c.name) = p.name_key) as exact
    from products p
    join public.cards c
      on c.language = 'en'
     and public.card_number_key(c.number) = p.number_key
     and p.name_key <> ''
     and (public.card_name_key(c.name) = p.name_key
          or public.card_name_key(c.name) like p.name_key || '%'
          or p.name_key like public.card_name_key(c.name) || '%')
  ), set_scores as (
    select set_id, count(distinct card_id) as n from matches group by set_id
  ), best as (
    select set_id from set_scores
    where n >= least(3, (select count(*) from products))
      and n * 2 >= (select max(n) from set_scores)
  ), chosen as (
    select distinct on (m.card_id) m.card_id, m.product_id, m.image
    from matches m join best b using (set_id)
    where m.image_base is null and m.image is not null
    order by m.card_id, m.exact desc, m.product_id
  ), written as (
    update public.cards k
    set image_base = ch.image,
        provider_ids = k.provider_ids || jsonb_build_object('tcgplayer', ch.product_id),
        updated_at = now()
    from chosen ch
    where k.id = ch.card_id and k.image_base is null
    returning 1
  )
  select count(*) into filled from written;

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgplayer-images', 'en', 'group-' || coalesce(payload->>'group', '?'), filled);
  return filled;
end;
$$;

revoke all on function public.fill_card_images(jsonb) from public, anon, authenticated;
grant execute on function public.fill_card_images(jsonb) to service_role;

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
           (c->>'tcgplayerId')::bigint as tcgplayer_id
    from jsonb_array_elements(payload->'cards') as c
    where coalesce(c->>'id', '') <> '' and coalesce(c->>'name', '') <> ''
  ), written as (
    insert into public.cards as k (language, tcgdex_id, set_id, name, number, sort_number, rarity, image_base, provider_ids, updated_at)
    select distinct on (i.tcgdex_id) lang, i.tcgdex_id, set_uuid, i.name, i.number, public.card_sort_number(i.number), i.rarity, i.image_base,
           jsonb_build_object('tcgplayer', i.tcgplayer_id), now()
    from incoming i
    order by i.tcgdex_id
    on conflict (language, tcgdex_id) do update set
      set_id = excluded.set_id,
      name = excluded.name,
      number = excluded.number,
      sort_number = excluded.sort_number,
      rarity = coalesce(excluded.rarity, k.rarity),
      image_base = coalesce(excluded.image_base, k.image_base),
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
