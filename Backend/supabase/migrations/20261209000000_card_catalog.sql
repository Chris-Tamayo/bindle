-- Phase 2: card catalog ingested from TCGdex (PRD: Card data, Data model).
-- Internal UUIDs are the primary keys; TCGdex IDs are kept as a mapping so
-- the provider can change without rewriting user data.

create table public.card_sets (
  id uuid primary key default gen_random_uuid(),
  language text not null check (language in ('en', 'ja')),
  tcgdex_id text not null,
  name text not null,
  normalized_name text generated always as (public.normalize_search_text(name)) stored,
  series_name text,
  release_date date,
  total_cards integer,
  official_cards integer,
  provider_ids jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (language, tcgdex_id)
);

create table public.cards (
  id uuid primary key default gen_random_uuid(),
  language text not null check (language in ('en', 'ja')),
  tcgdex_id text not null,
  set_id uuid not null references public.card_sets (id) on delete cascade,
  name text not null,
  normalized_name text generated always as (public.normalize_search_text(name)) stored,
  -- Printed number as TCGdex gives it ("006", "TG12", "SWSH050").
  number text not null,
  -- Numeric part of the number, for set-order sorting (master sets, Phase 6).
  sort_number integer,
  species_id text,
  variant text not null default 'normal',
  rarity text,
  -- TCGdex image base without extension; the app appends /low.webp or /high.webp.
  image_base text,
  provider_ids jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (language, tcgdex_id)
);

create index cards_normalized_name_trgm on public.cards using gin (normalized_name extensions.gin_trgm_ops);
create index cards_set_order on public.cards (set_id, sort_number, number);
create index cards_language on public.cards (language);
create index cards_number on public.cards (number);
create index cards_species on public.cards (species_id) where species_id is not null;
create index card_sets_language_release on public.card_sets (language, release_date desc);

-- One row per ingestion of one set, for monitoring the daily job.
create table public.ingestion_runs (
  id bigint generated always as identity primary key,
  source text not null,
  language text not null,
  set_tcgdex_id text not null,
  cards_upserted integer not null default 0,
  error text,
  created_at timestamptz not null default now()
);

-- Supabase grants this by default; repeated so search works on any Postgres.
grant usage on schema extensions to anon, authenticated, service_role;

-- The catalog is public, read-only data. Writes only through the service role.
alter table public.card_sets enable row level security;
alter table public.cards enable row level security;
alter table public.ingestion_runs enable row level security;

create policy "Catalog sets are public" on public.card_sets for select to anon, authenticated using (true);
create policy "Catalog cards are public" on public.cards for select to anon, authenticated using (true);
-- ingestion_runs: no policies, so only the service role can read or write it.

grant select on public.card_sets, public.cards to anon, authenticated;
grant all on public.card_sets, public.cards, public.ingestion_runs to service_role;

-- Leading integer of a printed card number: '006' -> 6, 'TG12' -> 12, 'SV-P' -> null.
create or replace function public.card_sort_number(number text)
returns integer
language sql
immutable
parallel safe
set search_path = ''
as $$
  select nullif(substring(number from '([0-9]+)'), '')::integer
$$;

-- Upserts one TCGdex set and its cards. Payload shape (from the ingestion job):
-- { "language": "en", "set": { "id", "name", "serie": {"name"}, "releaseDate", "cardCount": {"total","official"} },
--   "cards": [ { "id", "localId", "name", "image" } ] }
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

-- Card search for the picker and Search tab (PRD: Card picker).
-- Every query word must prefix a word of "name set number", or the name must be
-- a close fuzzy match (typos like "entie"). Exact name prefixes rank first.
create or replace function public.search_cards(
  query text default '',
  lang text default null,
  set_filter uuid default null,
  page_size integer default 30,
  page_offset integer default 0
)
returns table (
  id uuid,
  tcgdex_id text,
  name text,
  number text,
  language text,
  rarity text,
  image_base text,
  set_id uuid,
  set_name text,
  release_date date,
  score real
)
language sql
stable
security invoker
set search_path = ''
as $$
  with q as (
    select public.normalize_search_text(query) as nq,
           array_remove(regexp_split_to_array(public.normalize_search_text(query), ' '), '') as terms
  ), matched as (
    select c.*, s.name as set_name, s.release_date,
           case
             when q.nq = '' then 0
             when c.normalized_name = q.nq then 3
             when c.normalized_name like q.nq || '%' then 2
             else greatest(extensions.similarity(c.normalized_name, q.nq), extensions.word_similarity(q.nq, c.normalized_name))
           end::real as score
    from public.cards c
    join public.card_sets s on s.id = c.set_id
    cross join q
    where (lang is null or c.language = lang)
      and (set_filter is null or c.set_id = set_filter)
      and (
        q.nq = ''
        or not exists (
          select 1 from unnest(q.terms) as t
          where (c.normalized_name || ' ' || s.normalized_name || ' ' || lower(c.number)) !~ ('(^| )' || t)
        )
        or extensions.similarity(c.normalized_name, q.nq) > 0.3
        or extensions.word_similarity(q.nq, c.normalized_name) > 0.45
      )
  )
  select m.id, m.tcgdex_id, m.name, m.number, m.language, m.rarity, m.image_base,
         m.set_id, m.set_name, m.release_date, m.score
  from matched m
  order by m.score desc, m.release_date desc nulls last, m.sort_number nulls last, m.number
  limit least(greatest(page_size, 1), 100)
  offset greatest(page_offset, 0)
$$;

grant execute on function public.search_cards(text, text, uuid, integer, integer) to anon, authenticated;

-- Sets for the picker's set filter, newest first.
create or replace function public.list_card_sets(lang text default null)
returns table (id uuid, tcgdex_id text, name text, language text, release_date date, total_cards integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select s.id, s.tcgdex_id, s.name, s.language, s.release_date, s.total_cards
  from public.card_sets s
  where lang is null or s.language = lang
  order by s.release_date desc nulls last, s.name
$$;

grant execute on function public.list_card_sets(text) to anon, authenticated;
