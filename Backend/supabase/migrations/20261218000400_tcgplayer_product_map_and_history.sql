-- Map every English card to its TCGplayer product, not just the ones missing
-- an image, so TCGplayer price history (tcgcsv archive) can be joined to them.
-- fill_card_images now also records provider_ids.tcgplayer on matched cards
-- that already have a TCGdex image (their image is left alone), and prefers
-- the plain printing over labeled ones. Still returns images filled.
-- Re-run scripts/ingest-tcgplayer.sh images to map existing cards.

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
           nullif(p->>'image', '') as image,
           (p->>'name') like '%(%' as labeled
    from jsonb_array_elements(coalesce(payload->'products', '[]'::jsonb)) p
    where coalesce(p->>'number', '') <> '' and coalesce(p->>'name', '') <> ''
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
  ), chosen as (
    -- The plain printing ("Pikachu - 025/165") over labeled ones ("(Cosmos Holo)", "(Pokemon Center)").
    select distinct on (m.card_id) m.card_id, m.product_id, m.image, m.image_base, m.provider_ids
    from matches m join best b using (set_id)
    order by m.card_id, m.exact desc, m.labeled, m.product_id
  ), written as (
    update public.cards k
    set image_base = coalesce(k.image_base, ch.image),
        provider_ids = k.provider_ids || jsonb_build_object('tcgplayer', ch.product_id),
        updated_at = now()
    from chosen ch
    where k.id = ch.card_id
      and ((k.image_base is null and ch.image is not null) or k.provider_ids->>'tcgplayer' is null)
    returning (ch.image_base is null and ch.image is not null) as got_image
  )
  select count(*) filter (where got_image) into filled from written;

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgplayer-images', 'en', 'group-' || coalesce(payload->>'group', '?'), filled);
  return filled;
end;
$$;

revoke all on function public.fill_card_images(jsonb) from public, anon, authenticated;
grant execute on function public.fill_card_images(jsonb) to service_role;

create index if not exists cards_tcgplayer_id on public.cards (((provider_ids->>'tcgplayer')::bigint))
  where provider_ids ? 'tcgplayer';

-- Price history from the tcgcsv daily archive (scripts/backfill-price-history.py).
-- Payload: { "date": "2024-06-01", "rows": [ [productId, "Normal", market, low, mid, high], ... ] }
-- Writes price_snapshots only (never latest_prices), at 20:00 UTC of that day,
-- when tcgcsv takes its daily copy. Idempotent: a card/variant that already has
-- a TCGplayer snapshot that day is skipped. Returns rows written.
create or replace function public.import_price_history(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  day date := (payload->>'date')::date;
  at timestamptz := ((payload->>'date')::date + time '20:00') at time zone 'utc';
  written integer;
begin
  with incoming as (
    select (r->>0)::bigint as product_id,
           coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(r->>1, '')), '[^a-z0-9]+', '-', 'g')), ''), 'normal') as variant,
           nullif(r->>2, '')::numeric(12, 2) as market_price,
           nullif(r->>3, '')::numeric(12, 2) as low_price,
           nullif(r->>4, '')::numeric(12, 2) as mid_price,
           nullif(r->>5, '')::numeric(12, 2) as high_price
    from jsonb_array_elements(coalesce(payload->'rows', '[]'::jsonb)) r
  ), mapped as (
    select distinct on (c.id, i.variant) c.id as card_id, i.*
    from incoming i
    join public.cards c on c.provider_ids ? 'tcgplayer' and (c.provider_ids->>'tcgplayer')::bigint = i.product_id
    where i.market_price > 0
    order by c.id, i.variant
  ), inserted as (
    insert into public.price_snapshots (card_id, source, currency, variant, market_price, low_price, mid_price, high_price, provider_updated_at, captured_at)
    select m.card_id, 'tcgplayer', 'USD', m.variant, m.market_price, m.low_price, m.mid_price, m.high_price, at, at
    from mapped m
    where not exists (
      select 1 from public.price_snapshots s
      where s.card_id = m.card_id and s.source = 'tcgplayer' and s.variant = m.variant
        and s.captured_at >= at - interval '12 hours' and s.captured_at < at + interval '12 hours'
    )
    returning 1
  )
  select count(*) into written from inserted;

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgcsv-history', 'all', day::text, written);
  return written;
end;
$$;

revoke all on function public.import_price_history(jsonb) from public, anon, authenticated;
grant execute on function public.import_price_history(jsonb) to service_role;
