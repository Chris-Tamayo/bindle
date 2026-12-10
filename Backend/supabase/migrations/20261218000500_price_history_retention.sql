-- Price history that fits the free plan (Chris, 2026-12-10: monthly history on
-- free now, daily once the project moves to Pro).
-- price_snapshots stored every refresh of every price (~245 bytes a row with
-- indexes); with every set refreshed nightly that is ~17 MB a day and would
-- fill the free 500 MB database in weeks. Instead:
--  - price_history: one narrow row per card, source, printing and day, written
--    only when the price moved since the last stored day.
--  - prune_price_history(keep_daily_days) runs nightly: rows older than that
--    keep only the last row of each month. On Pro, raise the argument in the
--    cron job (e.g. 3650) to keep daily history.
--  - Existing snapshots move into price_history; price_snapshots is emptied
--    and no longer written (kept for now so nothing that names it breaks).

create table public.price_history (
  card_id uuid not null references public.cards (id) on delete cascade,
  source text not null,
  variant text not null,
  day date not null,
  market_price numeric(12, 2) not null check (market_price > 0),
  primary key (card_id, source, variant, day)
);

alter table public.price_history enable row level security;
create policy "Price history is public" on public.price_history for select to anon, authenticated using (true);
grant select on public.price_history to anon, authenticated;
grant all on public.price_history to service_role;

insert into public.price_history (card_id, source, variant, day, market_price)
select distinct on (card_id, source, variant, (captured_at at time zone 'utc')::date)
       card_id, source, variant, (captured_at at time zone 'utc')::date, market_price
from public.price_snapshots
order by card_id, source, variant, (captured_at at time zone 'utc')::date, captured_at desc
on conflict do nothing;

truncate public.price_snapshots;

-- Payload: { language, set, cards: [ { tcgdexId, rarity?, variants?, prices: [
--   { source, currency, variant, market, low?, mid?, high?, updated? } ] } ] }
-- A card with no prices this time keeps its last known ones; a card sent
-- without "variants" keeps its known printings. History goes to price_history
-- (changes only, one row per day); returns history rows written.
create or replace function public.ingest_card_prices(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  lang text := payload->>'language';
  written integer;
begin
  if lang not in ('en', 'ja') then raise exception 'unsupported language %', lang; end if;

  update public.cards k set rarity = c->>'rarity', updated_at = now()
  from jsonb_array_elements(coalesce(payload->'cards', '[]'::jsonb)) c
  where k.language = lang and k.tcgdex_id = c->>'tcgdexId'
    and coalesce(c->>'rarity', '') <> '' and k.rarity is distinct from c->>'rarity';

  update public.cards k
  set variants = array(select jsonb_array_elements_text(c->'variants') order by 1), updated_at = now()
  from jsonb_array_elements(coalesce(payload->'cards', '[]'::jsonb)) c
  where k.language = lang and k.tcgdex_id = c->>'tcgdexId'
    and jsonb_typeof(c->'variants') = 'array'
    and k.variants is distinct from array(select jsonb_array_elements_text(c->'variants') order by 1);

  with incoming as (
    select k.id as card_id, p->>'source' as source, upper(p->>'currency') as currency, p->>'variant' as variant,
           (p->>'market')::numeric(12, 2) as market_price, (p->>'low')::numeric(12, 2) as low_price,
           (p->>'mid')::numeric(12, 2) as mid_price, (p->>'high')::numeric(12, 2) as high_price,
           nullif(p->>'updated', '')::timestamptz as provider_updated_at
    from jsonb_array_elements(coalesce(payload->'cards', '[]'::jsonb)) c
    join public.cards k on k.language = lang and k.tcgdex_id = c->>'tcgdexId'
    cross join jsonb_array_elements(coalesce(c->'prices', '[]'::jsonb)) p
    where p->>'source' in ('tcgplayer', 'cardmarket')
      and coalesce(p->>'variant', '') <> ''
      and (p->>'market')::numeric > 0
  ), history as (
    -- One row per card, printing and day, and only when the price moved since
    -- the last stored day: a flat price costs nothing.
    insert into public.price_history as h (card_id, source, variant, day, market_price)
    select distinct on (i.card_id, i.source, i.variant) i.card_id, i.source, i.variant, current_date, i.market_price
    from incoming i
    where (
      select p.market_price from public.price_history p
      where p.card_id = i.card_id and p.source = i.source and p.variant = i.variant and p.day < current_date
      order by p.day desc limit 1
    ) is distinct from i.market_price
    order by i.card_id, i.source, i.variant
    on conflict (card_id, source, variant, day) do update set market_price = excluded.market_price
      where h.market_price is distinct from excluded.market_price
    returning 1
  ), latest as (
    insert into public.latest_prices as l (card_id, source, variant, currency, market_price, low_price, provider_updated_at, captured_at)
    select distinct on (card_id, source, variant) card_id, source, variant, currency, market_price, low_price, provider_updated_at, now()
    from incoming
    on conflict (card_id, source, variant) do update set
      currency = excluded.currency, market_price = excluded.market_price, low_price = excluded.low_price,
      provider_updated_at = excluded.provider_updated_at, captured_at = excluded.captured_at
    returning 1
  )
  select count(*) into written from history;

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgdex-prices', lang, coalesce(payload->>'set', ''), written);
  return written;
end;
$$;
revoke all on function public.ingest_card_prices(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_card_prices(jsonb) to service_role;

-- Price history from the tcgcsv daily archive (scripts/backfill-price-history.py).
-- Payload: { "date": "2024-06-01", "rows": [ [productId, "Normal", market, low, mid, high], ... ] }
-- Matched to cards by provider_ids.tcgplayer. Never touches latest_prices;
-- an existing row for that card, printing and day is kept. Returns rows written.
create or replace function public.import_price_history(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  day date := (payload->>'date')::date;
  written integer;
begin
  with incoming as (
    select (r->>0)::bigint as product_id,
           coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(r->>1, '')), '[^a-z0-9]+', '-', 'g')), ''), 'normal') as variant,
           nullif(r->>2, '')::numeric(12, 2) as market_price
    from jsonb_array_elements(coalesce(payload->'rows', '[]'::jsonb)) r
  ), inserted as (
    insert into public.price_history (card_id, source, variant, day, market_price)
    select distinct on (c.id, i.variant) c.id, 'tcgplayer', i.variant, day, i.market_price
    from incoming i
    join public.cards c on c.provider_ids ? 'tcgplayer' and (c.provider_ids->>'tcgplayer')::bigint = i.product_id
    where i.market_price > 0
    order by c.id, i.variant
    on conflict do nothing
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

-- Keeps every day for the last keep_daily_days, then the last row of each
-- month. Returns rows deleted.
create or replace function public.prune_price_history(keep_daily_days integer default 14)
returns integer
language sql
security definer
set search_path = ''
as $$
  with doomed as (
    delete from public.price_history h
    where h.day < current_date - greatest(keep_daily_days, 1)
      and exists (
        select 1 from public.price_history later
        where later.card_id = h.card_id and later.source = h.source and later.variant = h.variant
          and later.day > h.day and later.day < (date_trunc('month', h.day) + interval '1 month')::date
      )
    returning 1
  )
  select count(*)::integer from doomed
$$;

revoke all on function public.prune_price_history(integer) from public, anon, authenticated;
grant execute on function public.prune_price_history(integer) to service_role;

do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron') then
    raise notice 'pg_cron not installed; price history pruning not scheduled';
    return;
  end if;
  -- After the last nightly price slot (08:55 UTC).
  perform cron.schedule('prune-price-history', '30 9 * * *', $job$ select public.prune_price_history(14) $job$);
end
$outer$;
