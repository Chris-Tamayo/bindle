-- Catalog completeness (audit of the live catalog, 2026-12-10).
--
--  1. cards.image_source / borrowed_from_card_id: where each picture comes
--     from. 'borrowed' is reserved for a reprint showing its original's photo;
--     nothing sets it yet.
--  2. fill_card_images: copies the picture of the exact TCGplayer product a
--     card is linked to (TCGdex's own link or an earlier match) before any
--     name + number guessing; a card that is the only exact match for a
--     product is linked even in groups that span many sets (Alternate Art
--     Promos); a hand-kept table links the few cards no rule can.
--  3. A printing without a picture borrows its twin's (same set, number and
--     name) across printings.
--  4. ingest_tcgplayer_set takes a set position for cards printed without a
--     number (vintage Japanese sets).
--  5. ingest_tcgplayer_extras: English cards TCGdex lists none of (Jumbo
--     Cards, My First Battle...) from their TCGplayer groups.
--  6. set_coverage: per set, our cards against what the source listed and
--     counted, and cards without a picture or a link; ingestion_runs.status
--     records retries and failures; catalog_health() sums it all up for the
--     health function.
--  7. Nightly rotation: every set is re-read from its source every 3-4 weeks,
--     not only the newest ones.

-- 1. Picture sources --------------------------------------------------------

alter table public.cards
  add column if not exists image_source text check (image_source in ('tcgdex', 'tcgplayer', 'borrowed')),
  add column if not exists borrowed_from_card_id uuid references public.cards (id) on delete set null;

update public.cards
set image_source = case when image_base like 'https://tcgplayer-cdn.tcgplayer.com/%' then 'tcgplayer' else 'tcgdex' end
where image_base is not null and image_source is null;

-- Name spellings TCGdex and TCGplayer write differently, before keying:
-- "Gyarados ☆ δ" = "Gyarados Star (Delta Species)", "δ Rainbow Energy" =
-- "Delta Rainbow Energy", "Nidoran♀" = "Nidoran F", "Unit Energy
-- FightingDarknessFairy" = "Unit Energy FDY".
create or replace function public.card_name_spelling(name text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select case
    when n ~ '^Unit Energy [A-Za-z]+$' then 'Unit Energy ' ||
      replace(replace(replace(replace(replace(replace(replace(replace(replace(substring(n from 13),
        'Lightning', 'L'), 'Psychic', 'P'), 'Metal', 'M'), 'Grass', 'G'), 'Fire', 'R'), 'Water', 'W'),
        'Fighting', 'F'), 'Darkness', 'D'), 'Fairy', 'Y')
    else n
  end
  from (
    select regexp_replace(regexp_replace(
             replace(replace(replace(coalesce(name, ''), '☆', ' Star'), '♀', ' F'), '♂', ' M'),
             '^\s*δ\s*', 'Delta '), '\s*δ', '', 'g') as n
  ) spelled
$$;

create or replace function public.card_name_key(name text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select replace(
           regexp_replace(public.normalize_search_text(regexp_replace(public.card_name_spelling(name), '\s*[\(\[].*$', '')), '^basic ', ''),
           ' ', '')
$$;

-- 6a. Run status and coverage -----------------------------------------------

alter table public.ingestion_runs
  add column if not exists status text not null default 'ok' check (status in ('ok', 'retried', 'error'));
create index if not exists ingestion_runs_recent on public.ingestion_runs (created_at desc);

-- Payload: { "source": "tcgdex", "language": "en", "set": "sv08", "status": "error", "error": "TCGdex 500 for ..." }
create or replace function public.record_ingest_run(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(payload->>'status', '') not in ('retried', 'error') then
    raise exception 'status must be retried or error';
  end if;
  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted, status, error)
  values (coalesce(payload->>'source', '?'), coalesce(payload->>'language', '?'), coalesce(payload->>'set', '?'), 0,
          payload->>'status', left(payload->>'error', 2000));
  return 1;
end;
$$;
revoke all on function public.record_ingest_run(jsonb) from public, anon, authenticated;
grant execute on function public.record_ingest_run(jsonb) to service_role;

-- One row per set, refreshed whenever the set is ingested or its pictures change.
create table if not exists public.set_coverage (
  set_id uuid primary key references public.card_sets (id) on delete cascade,
  language text not null,
  -- 'tcgdex' or 'tcgplayer': where the set's cards come from.
  source text not null,
  our_cards integer not null,
  -- Cards the source listed on its last read; null until the set is read again.
  upstream_listed integer,
  -- The source's own count (TCGdex cardCount.total); can exceed what it lists.
  upstream_total integer,
  missing_image integer not null,
  missing_link integer not null,
  checked_at timestamptz not null default now()
);
alter table public.set_coverage enable row level security;
-- No policies: only the service role reads it, through catalog_health.
revoke all on public.set_coverage from public, anon, authenticated;
grant all on public.set_coverage to service_role;

-- 3. A printing without a picture takes its plain twin's: same set, same
-- name, same number (or both printed without one). Returns how many cards it filled.
create or replace function public.borrow_printing_images(target_set uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  filled integer;
begin
  with donors as (
    select distinct on (k.id) k.id as card_id, d.id as donor_id, d.image_base, d.image_source
    from public.cards k
    join public.cards d
      on d.set_id = k.set_id and d.id <> k.id
     and d.image_base is not null and d.borrowed_from_card_id is null
     -- Only the plain printing lends its picture, as the TCGplayer payload does:
     -- a plain card never shows a Master Ball Pattern photo.
     and d.variant = 'normal'
     and public.card_name_key(d.name) = public.card_name_key(k.name)
     and ((k.number <> '' and public.card_number_key(d.number) = public.card_number_key(k.number))
          or (k.number = '' and d.number = ''))
    where k.set_id = target_set and k.image_base is null
    order by k.id, d.tcgdex_id
  ), written as (
    update public.cards k
    set image_base = d.image_base, image_source = d.image_source, borrowed_from_card_id = d.donor_id, updated_at = now()
    from donors d
    where k.id = d.card_id
    returning 1
  )
  select count(*) into filled from written;
  return filled;
end;
$$;
revoke all on function public.borrow_printing_images(uuid) from public, anon, authenticated;
grant execute on function public.borrow_printing_images(uuid) to service_role;

-- Recounts one set. `listed` and `total` are what the source said this time;
-- null keeps the last known value (a picture-only pass doesn't read the set).
create or replace function public.refresh_set_coverage(target_set uuid, listed integer default null, total integer default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.borrow_printing_images(target_set);
  insert into public.set_coverage as v (set_id, language, source, our_cards, upstream_listed, upstream_total, missing_image, missing_link, checked_at)
  select s.id, s.language,
         case when s.provider_ids ? 'tcgdex' then 'tcgdex' else 'tcgplayer' end,
         count(c.id),
         listed,
         coalesce(total, case when s.provider_ids ? 'tcgdex' then s.total_cards end),
         count(c.id) filter (where c.image_base is null),
         count(c.id) filter (where coalesce(c.provider_ids->>'tcgplayer', '') = ''),
         now()
  from public.card_sets s
  left join public.cards c on c.set_id = s.id
  where s.id = target_set
  group by s.id
  on conflict (set_id) do update set
    our_cards = excluded.our_cards,
    upstream_listed = coalesce(listed, v.upstream_listed),
    upstream_total = coalesce(excluded.upstream_total, v.upstream_total),
    missing_image = excluded.missing_image,
    missing_link = excluded.missing_link,
    checked_at = now();
end;
$$;
revoke all on function public.refresh_set_coverage(uuid, integer, integer) from public, anon, authenticated;
grant execute on function public.refresh_set_coverage(uuid, integer, integer) to service_role;

-- 2. Links no rule can make ---------------------------------------------------
-- TCGdex gives no TCGplayer id for these and the names differ beyond what
-- card_name_spelling covers. Checked by hand against tcgcsv (audit 2026-12-10).
create table if not exists public.card_link_overrides (
  language text not null,
  set_tcgdex_id text not null,
  number text not null,
  tcgplayer_id bigint not null,
  note text,
  primary key (language, set_tcgdex_id, number)
);
alter table public.card_link_overrides enable row level security;
revoke all on public.card_link_overrides from public, anon, authenticated;
grant all on public.card_link_overrides to service_role;

insert into public.card_link_overrides (language, set_tcgdex_id, number, tcgplayer_id, note) values
  ('en', 'xy12', '109', 124122, 'Imakuni?''s Exeggutor; TCGdex names it in Japanese'),
  ('en', 'neo4', '33', 84593, 'TCGplayer spells it "Dark Exeggcutor"'),
  ('en', 'sm8', '177', 179006, 'TCGplayer abbreviates "Fairy Charm Dragon" to "Fairy Charm O"'),
  ('en', 'xyp', 'XY202', 127434, 'TCGplayer lists it under League & Championship Cards')
on conflict (language, set_tcgdex_id, number) do update set tcgplayer_id = excluded.tcgplayer_id, note = excluded.note;

create or replace function public.apply_link_overrides()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  linked integer;
begin
  with written as (
    update public.cards k
    set provider_ids = k.provider_ids || jsonb_build_object('tcgplayer', o.tcgplayer_id), updated_at = now()
    from public.card_link_overrides o
    join public.card_sets s on s.language = o.language and s.tcgdex_id = o.set_tcgdex_id
    where k.set_id = s.id and k.number = o.number
      and not (k.provider_ids ? 'tcgplayer_printings')
      and (k.provider_ids->>'tcgplayer') is distinct from o.tcgplayer_id::text
    returning 1
  )
  select count(*) into linked from written;
  return linked;
end;
$$;
revoke all on function public.apply_link_overrides() from public, anon, authenticated;
grant execute on function public.apply_link_overrides() to service_role;

-- 2. Pictures and links for English cards from one TCGplayer group ---------
-- Payload: { "group": 17674, "exactOnly": false, "products": [ { "productId", "name", "number", "image" } ] }
-- exactOnly skips name + number matching (groups of jumbo or kit printings).
create or replace function public.fill_card_images(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  from_links integer;
  from_matches integer;
  touched uuid[];
  linked_sets uuid[];
  target uuid;
begin
  -- Exact links first: the product TCGdex (tcgplayer_printings) or an earlier
  -- match (tcgplayer) already names for the card. No guessing involved.
  with products as (
    select (p->>'productId')::bigint as product_id, nullif(p->>'image', '') as image
    from jsonb_array_elements(coalesce(payload->'products', '[]'::jsonb)) p
    where coalesce(p->>'productId', '') ~ '^[0-9]+$'
  ), links as (
    select distinct on (k.id) k.id as card_id, p.image
    from public.cards k
    cross join lateral (
      select k.provider_ids->>'tcgplayer' as product, 0 as rank
      union all
      select e.value, 1 from jsonb_each_text(coalesce(k.provider_ids->'tcgplayer_printings', '{}'::jsonb)) e
    ) l
    join products p on p.product_id = case when l.product ~ '^[0-9]+$' then l.product::bigint end
    -- A card showing a twin's picture takes its own as soon as TCGplayer has one.
    where k.language = 'en' and (k.image_base is null or k.borrowed_from_card_id is not null) and p.image is not null
    order by k.id, l.rank, p.product_id
  ), written as (
    update public.cards k
    set image_base = l.image, image_source = 'tcgplayer', borrowed_from_card_id = null, updated_at = now()
    from links l
    where k.id = l.card_id
    returning k.set_id
  )
  select count(*), array_agg(distinct set_id) into from_links, linked_sets from written;

  -- Then name + number matching, for cards with no exact link.
  with settings as (
    select coalesce((payload->>'exactOnly')::boolean, false) as exact_only
  ), products as (
    select (p->>'productId')::bigint as product_id,
           public.card_name_key(p->>'name') as name_key,
           public.card_number_key(p->>'number') as number_key,
           nullif(p->>'image', '') as image,
           (p->>'name') like '%(%' as labeled
    from jsonb_array_elements(coalesce(payload->'products', '[]'::jsonb)) p
    where coalesce(p->>'number', '') <> '' and coalesce(p->>'name', '') <> ''
      and not (select exact_only from settings)
  ), matches as (
    select c.id as card_id, c.set_id, c.image_base, c.provider_ids, p.product_id, p.image, p.labeled,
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
  ), candidates as (
    select m.* from matches m join best b using (set_id)
    union all
    -- A group spanning many sets (Alternate Art Promos, League cards) has one
    -- card per set, so no set scores; there an exact name match that is the
    -- only card the product matches is still certain.
    select m.* from matches m
    where not exists (select 1 from best)
      and m.exact and (select count(*) from matches m2 where m2.product_id = m.product_id) = 1
  ), chosen as (
    -- The plain printing ("Pikachu - 025/165") over labeled ones ("(Cosmos Holo)", "(Pokemon Center)").
    select distinct on (m.card_id) m.card_id, m.set_id, m.product_id, m.image, m.image_base, m.provider_ids
    from candidates m
    order by m.card_id, m.exact desc, m.labeled, m.product_id
  ), written as (
    update public.cards k
    set image_base = coalesce(k.image_base, ch.image),
        image_source = case when k.image_base is null and ch.image is not null then 'tcgplayer' else k.image_source end,
        -- A TCGdex-provided link (tcgplayer_printings) is exact; never replace it with a guess.
        provider_ids = case when k.provider_ids ? 'tcgplayer_printings' then k.provider_ids
                            else k.provider_ids || jsonb_build_object('tcgplayer', ch.product_id) end,
        updated_at = now()
    from chosen ch
    where k.id = ch.card_id
      and ((k.image_base is null and ch.image is not null) or k.provider_ids->>'tcgplayer' is null)
    returning ch.set_id, (ch.image_base is null and ch.image is not null) as got_image
  )
  select count(*) filter (where got_image), array_agg(distinct set_id) into from_matches, touched from written;

  perform public.apply_link_overrides();

  foreach target in array coalesce(touched, '{}') || coalesce(linked_sets, '{}') loop
    perform public.refresh_set_coverage(target);
  end loop;

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgplayer-images', 'en', 'group-' || coalesce(payload->>'group', '?'), from_links + from_matches);
  return from_links + from_matches;
end;
$$;
revoke all on function public.fill_card_images(jsonb) from public, anon, authenticated;
grant execute on function public.fill_card_images(jsonb) to service_role;

-- TCGdex sets: same as before, plus the picture source and the set's coverage.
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
    insert into public.cards as k (language, tcgdex_id, set_id, name, number, sort_number, image_base, image_source, provider_ids, updated_at)
    select lang, i.tcgdex_id, set_uuid, i.name, coalesce(i.number, ''), public.card_sort_number(i.number), i.image_base,
           case when i.image_base is not null then 'tcgdex' end,
           jsonb_build_object('tcgdex', i.tcgdex_id), now()
    from incoming i
    on conflict (language, tcgdex_id) do update set
      set_id = excluded.set_id,
      name = excluded.name,
      number = excluded.number,
      sort_number = excluded.sort_number,
      image_base = coalesce(excluded.image_base, k.image_base),
      image_source = case when excluded.image_base is not null then 'tcgdex' else k.image_source end,
      borrowed_from_card_id = case when excluded.image_base is not null then null else k.borrowed_from_card_id end,
      updated_at = now()
    returning 1
  )
  select count(*) into upserted from written;

  perform public.refresh_set_coverage(set_uuid,
    (select count(*)::integer from jsonb_array_elements(coalesce(payload->'cards', '[]'::jsonb)) c
     where coalesce(c->>'id', '') <> '' and coalesce(c->>'name', '') <> ''),
    (set_json->'cardCount'->>'total')::integer);

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgdex', lang, set_json->>'id', upserted);

  return upserted;
end;
$$;
revoke all on function public.ingest_tcgdex_set(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_tcgdex_set(jsonb) to service_role;

-- 4. Japanese sets from TCGplayer: as before, plus `sortOrder` for cards
-- printed without a number, the picture source and the set's coverage.
-- Payload (Backend/supabase/functions/_shared/tcgplayer.ts toJapaneseSetPayload):
-- { "language": "ja", "set": { "id": "tcgplayer-23722", "name": "Pokemon Jungle", ... },
--   "cards": [ { "id": "tcgplayer-576610", "localId": "", "name": "Bellsprout", "sortOrder": 1, "image", "tcgplayerId" } ] }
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
           (c->>'tcgplayerId')::bigint as tcgplayer_id,
           (c->>'sortOrder')::integer as sort_order
    from jsonb_array_elements(payload->'cards') as c
    where coalesce(c->>'id', '') <> '' and coalesce(c->>'name', '') <> ''
  ), written as (
    insert into public.cards as k (language, tcgdex_id, set_id, name, number, sort_number, variant, rarity, image_base, image_source, provider_ids, updated_at)
    select distinct on (i.tcgdex_id) lang, i.tcgdex_id, set_uuid, i.name, i.number,
           coalesce(i.sort_order, public.card_sort_number(i.number)), i.variant, i.rarity, i.image_base,
           case when i.image_base is not null then 'tcgplayer' end,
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
      -- TCGplayer is the only source for these cards, so its image (or lack of one) wins;
      -- refresh_set_coverage then lends a printing twin's picture again where needed.
      image_base = excluded.image_base,
      image_source = excluded.image_source,
      borrowed_from_card_id = null,
      provider_ids = k.provider_ids || excluded.provider_ids,
      updated_at = now()
    returning 1
  )
  select count(*) into upserted from written;

  perform public.refresh_set_coverage(set_uuid, jsonb_array_length(payload->'cards'), null);

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgplayer', lang, set_json->>'id', upserted);

  return upserted;
end;
$$;
revoke all on function public.ingest_tcgplayer_set(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_tcgplayer_set(jsonb) to service_role;

-- 5. English cards TCGdex lists none of, from a TCGplayer group --------------
-- Payload (tcgplayer.ts toEnglishExtraPayload):
-- { "language": "en", "group": 23330, "target": "mfb", "exclude": ["tk-sm-r"],
--   "set": { "id": "tcgplayer-23330", "name": "My First Battle", "releaseDate" },
--   "cards": [ { "id": "tcgplayer-523985", "localId": "", "name": "Bulbasaur", "sortOrder", "image", "tcgplayerId" } ] }
--
-- With a target that already has TCGdex cards, only what it lacks is added:
--  - a numbered card whose number the set doesn't have, when exactly one
--    product has that number once the excluded sets' cards (a kit's other
--    deck) are set aside; two candidates for one number are left out;
--  - a card without a number, beyond as many of that name as the set has.
-- A target with no TCGdex cards (Jumbo cards), or no target, takes every card.
create or replace function public.ingest_tcgplayer_extras(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  set_json jsonb := payload->'set';
  target_uuid uuid;
  fill_only boolean;
  upserted integer;
begin
  if payload->>'language' <> 'en' then
    raise exception 'extras are English';
  end if;
  if jsonb_array_length(coalesce(payload->'cards', '[]'::jsonb)) = 0 then
    return 0;
  end if;

  if coalesce(payload->>'target', '') <> '' then
    select id into target_uuid from public.card_sets where language = 'en' and tcgdex_id = payload->>'target';
    if target_uuid is null then
      raise exception 'target set % not found', payload->>'target';
    end if;
  else
    if coalesce(set_json->>'id', '') = '' or coalesce(set_json->>'name', '') = '' then
      raise exception 'set id and name are required';
    end if;
    insert into public.card_sets as s (language, tcgdex_id, name, release_date, total_cards, provider_ids, updated_at)
    values ('en', set_json->>'id', set_json->>'name', nullif(set_json->>'releaseDate', '')::date,
            jsonb_array_length(payload->'cards'),
            jsonb_build_object('tcgplayer', replace(set_json->>'id', 'tcgplayer-', '')::bigint), now())
    on conflict (language, tcgdex_id) do update set
      name = excluded.name, release_date = coalesce(excluded.release_date, s.release_date),
      total_cards = excluded.total_cards, updated_at = now()
    returning s.id into target_uuid;
  end if;

  fill_only := exists (select 1 from public.cards where set_id = target_uuid and tcgdex_id not like 'tcgplayer-%');

  with incoming as (
    select c->>'id' as tcgdex_id, coalesce(c->>'localId', '') as number, c->>'name' as name,
           nullif(c->>'rarity', '') as rarity, nullif(c->>'image', '') as image_base,
           coalesce(nullif(c->>'variant', ''), 'normal') as variant,
           (c->>'tcgplayerId')::bigint as tcgplayer_id,
           (c->>'sortOrder')::integer as sort_order,
           public.card_number_key(coalesce(c->>'localId', '')) as number_key,
           public.card_name_key(c->>'name') as name_key
    from jsonb_array_elements(payload->'cards') as c
    where coalesce(c->>'id', '') <> '' and coalesce(c->>'name', '') <> ''
  ), existing as (
    select public.card_number_key(number) as number_key, public.card_name_key(name) as name_key
    from public.cards where set_id = target_uuid and tcgdex_id not like 'tcgplayer-%'
  ), excluded_cards as (
    select public.card_number_key(c.number) as number_key, public.card_name_key(c.name) as name_key
    from public.cards c join public.card_sets s on s.id = c.set_id
    where s.language = 'en' and s.tcgdex_id in (select jsonb_array_elements_text(coalesce(payload->'exclude', '[]'::jsonb)))
  ), open_numbered as (
    select i.* from incoming i
    where i.number_key <> ''
      and not exists (select 1 from existing e where e.number_key = i.number_key)
      and not exists (select 1 from excluded_cards x where x.number_key = i.number_key and x.name_key = i.name_key)
  ), wanted as (
    select i.* from incoming i where not fill_only
    union all
    select o.* from open_numbered o
    where fill_only and (select count(*) from open_numbered o2 where o2.number_key = o.number_key) = 1
    union all
    select n.tcgdex_id, n.number, n.name, n.rarity, n.image_base, n.variant, n.tcgplayer_id, n.sort_order, n.number_key, n.name_key
    from (
      select i.*, row_number() over (partition by i.name_key order by i.tcgplayer_id) as nth
      from incoming i where i.number_key = ''
    ) n
    where fill_only and n.nth > (select count(*) from existing e where e.name_key = n.name_key)
  ), written as (
    insert into public.cards as k (language, tcgdex_id, set_id, name, number, sort_number, variant, rarity, image_base, image_source, provider_ids, updated_at)
    select distinct on (w.tcgdex_id) 'en', w.tcgdex_id, target_uuid, w.name, w.number,
           -- After the set's own cards when filling gaps.
           coalesce(w.sort_order + case when fill_only then 10000 else 0 end, public.card_sort_number(w.number)),
           w.variant, w.rarity, w.image_base,
           case when w.image_base is not null then 'tcgplayer' end,
           jsonb_build_object('tcgplayer', w.tcgplayer_id), now()
    from wanted w
    order by w.tcgdex_id
    on conflict (language, tcgdex_id) do update set
      set_id = excluded.set_id, name = excluded.name, number = excluded.number, sort_number = excluded.sort_number,
      variant = excluded.variant, rarity = excluded.rarity,
      image_base = excluded.image_base, image_source = excluded.image_source, borrowed_from_card_id = null,
      provider_ids = k.provider_ids || excluded.provider_ids, updated_at = now()
    returning 1
  )
  select count(*) into upserted from written;

  perform public.refresh_set_coverage(target_uuid);

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgplayer-extras', 'en', coalesce(nullif(payload->>'target', ''), set_json->>'id'), upserted);
  return upserted;
end;
$$;
revoke all on function public.ingest_tcgplayer_extras(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_tcgplayer_extras(jsonb) to service_role;

-- 6b. The catalog at a glance, for the health function ----------------------
-- ok is false when a set has fewer cards than its source listed, an ingest
-- failed twice in the last day, or a set hasn't been re-read in 35 days
-- (the nightly rotation covers every set in about 4 weeks).
create or replace function public.catalog_health(payload jsonb default '{}'::jsonb)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with coverage as (
    select v.*, s.name, s.tcgdex_id,
           greatest(coalesce(v.upstream_listed, 0) - v.our_cards, 0) as missing_cards
    from public.set_coverage v join public.card_sets s on s.id = v.set_id
  ), runs as (
    select count(*) filter (where status = 'error') as failed,
           count(*) filter (where status = 'retried') as retried,
           max(created_at) as last_run
    from public.ingestion_runs
    where created_at > now() - interval '1 day'
  ), summary as (
    select count(*) filter (where missing_cards > 0) as sets_missing_cards,
           coalesce(sum(missing_cards), 0) as cards_missing,
           coalesce(sum(missing_image), 0) as cards_without_image,
           coalesce(sum(missing_link) filter (where language = 'en'), 0) as cards_without_link,
           count(*) filter (where upstream_total > upstream_listed) as sets_short_upstream,
           count(*) filter (where checked_at < now() - interval '35 days') as stale_sets
    from coverage
  )
  select jsonb_build_object(
    'ok', s.sets_missing_cards = 0 and r.failed = 0 and s.stale_sets = 0,
    'sets', (select count(*) from public.card_sets),
    'cards', (select count(*) from public.cards),
    'sets_missing_cards', s.sets_missing_cards,
    'cards_missing', s.cards_missing,
    'cards_without_image', s.cards_without_image,
    'cards_without_link', s.cards_without_link,
    'sets_short_upstream', s.sets_short_upstream,
    'stale_sets', s.stale_sets,
    'failed_runs_24h', r.failed,
    'retried_runs_24h', r.retried,
    'last_run_at', r.last_run,
    'worst_sets', coalesce((
      select jsonb_agg(jsonb_build_object(
               'set', w.tcgdex_id, 'name', w.name, 'language', w.language, 'cards', w.our_cards,
               'listed', w.upstream_listed, 'missing_cards', w.missing_cards,
               'without_image', w.missing_image, 'without_link', w.missing_link)
             order by w.missing_cards desc, w.missing_image desc)
      from (select * from coverage
            where missing_cards > 0 or missing_image > 0
            order by missing_cards desc, missing_image desc limit 10) w), '[]'::jsonb)
  )
  from summary s, runs r
$$;
revoke all on function public.catalog_health(jsonb) from public, anon, authenticated;
grant execute on function public.catalog_health(jsonb) to service_role;

-- Today's state: links from the hand-kept table, twins' pictures, and a
-- coverage row for every set (listed counts arrive with each set's next read).
select public.apply_link_overrides();
select public.refresh_set_coverage(id) from public.card_sets;

-- 7. Nightly rotation ---------------------------------------------------------
-- Hosted only (pg_cron + pg_net + Vault), same secrets as the other jobs. Each
-- day's slice is split over several calls (part=N) so no call runs near the
-- edge function time limit.
--   05:00-05:20 refresh-tcgdex-rotation     3 calls x 3 English TCGdex sets: about every 23 days
--   05:30-05:40 refresh-tcgplayer-rotation  2 calls x 10 Japanese groups (every 24 days)
--   05:50       refresh-tcgplayer-images    10 English picture groups (every 3-4 weeks) and the English extras
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron')
     or not exists (select 1 from pg_namespace where nspname = 'net') then
    raise notice 'pg_cron or pg_net not installed; rotation schedule skipped';
    return;
  end if;

  perform cron.schedule('refresh-tcgdex-rotation', '0,10,20 5 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgdex?lang=en&rotate=3&parts=3&part='
             || (extract(minute from now() at time zone 'utc')::int / 10)::text,
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);

  perform cron.schedule('refresh-tcgplayer-rotation', '30,40 5 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgplayer?lang=ja&rotate=10&parts=2&part='
             || ((extract(minute from now() at time zone 'utc')::int - 30) / 10)::text,
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);

  perform cron.schedule('refresh-tcgplayer-images', '50 5 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgplayer?' || query,
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    from unnest(array['lang=en&images=1&rotate=10', 'lang=en&extras=1']) as query
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);
end
$outer$;
