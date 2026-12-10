-- Card printings for master-set tiers (PRD v1.4 B): Standard is one of every
-- numbered card, Master every printing from packs, Grand Master every
-- printing we have data for. The daily price job already fetches each card
-- from TCGdex, so it records the printings too.

alter table public.cards add column if not exists variants text[] not null default '{}';

-- Payload: { language, set, cards: [ { tcgdexId, rarity?, variants?, prices: [
--   { source, currency, variant, market, low?, mid?, high?, updated? } ] } ] }
-- A card with no prices this time keeps its last known ones; a card sent
-- without "variants" keeps its known printings.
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
  ), snapshots as (
    insert into public.price_snapshots (card_id, source, currency, variant, market_price, low_price, mid_price, high_price, provider_updated_at)
    select card_id, source, currency, variant, market_price, low_price, mid_price, high_price, provider_updated_at from incoming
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
  select count(*) into written from snapshots;

  insert into public.ingestion_runs (source, language, set_tcgdex_id, cards_upserted)
  values ('tcgdex-prices', lang, coalesce(payload->>'set', ''), written);
  return written;
end;
$$;
revoke all on function public.ingest_card_prices(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_card_prices(jsonb) to service_role;

-- A set's cards in set order, now with each card's printings. The return
-- type changes, so the function is replaced rather than altered.
drop function if exists public.set_cards(uuid);
create function public.set_cards(target_set uuid)
returns table (
  id uuid, tcgdex_id text, name text, number text, language text, rarity text, image_base text,
  set_name text, set_total integer, variants text[]
)
language sql
stable
security invoker
set search_path = ''
as $$
  select c.id, c.tcgdex_id, c.name, c.number, c.language, c.rarity, c.image_base, s.name, s.total_cards, c.variants
  from public.cards c join public.card_sets s on s.id = c.set_id
  where c.set_id = target_set
  -- Plain numbers first in numeric order, then subsets like TG01 or SV-P.
  order by (c.number ~ '^[0-9]+$') desc, c.sort_number nulls last, c.number, c.tcgdex_id
  limit 1000
$$;
grant execute on function public.set_cards(uuid) to anon, authenticated;

-- Which of our printings a provider's price variant is: TCGplayer says
-- "holofoil", "reverse-holofoil", "1stEditionHolofoil", "unlimited"...
-- Poké Ball, Master Ball and stamped printings have no TCGplayer variant, so
-- they match nothing and show "No price data" rather than a substitute.
create or replace function public.price_printing(provider_variant text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when v like '%reverse%' then 'reverse'
    when v like '%1stedition%' or v like '%firstedition%' then 'first-edition'
    when v like '%holo%' then 'holo'
    when v in ('normal', 'unlimited') then 'normal'
    else v
  end
  from (select lower(regexp_replace(coalesce(provider_variant, ''), '[^A-Za-z0-9]', '', 'g')) as v) x
$$;

-- TCGplayer USD market price of one printing. Never another printing's.
create or replace function public.printing_price(card uuid, printing text)
returns table (variant text, currency text, market_price numeric, provider_updated_at timestamptz, captured_at timestamptz)
language sql
stable
set search_path = ''
as $$
  select l.variant, l.currency, l.market_price, l.provider_updated_at, l.captured_at
  from public.latest_prices l
  where l.card_id = card and l.source = 'tcgplayer' and l.currency = 'USD'
    and public.price_printing(l.variant) = printing
  order by l.market_price
  limit 1
$$;

-- Prices for a list of device cards: [{ key, id?, tcgdexId?, language, variant? }]
-- -> [{ key, cardId, variant, currency, marketPrice, updatedAt }]. A ref with a
-- printing gets that printing's price only; without one, the main printing's.
create or replace function public.card_prices(refs jsonb)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'key', r->>'key', 'cardId', k.card_id, 'variant', p.variant, 'currency', p.currency,
    'marketPrice', p.market_price, 'updatedAt', coalesce(p.provider_updated_at, p.captured_at))), '[]'::jsonb)
  from (select r from jsonb_array_elements(coalesce(refs, '[]'::jsonb)) r limit 500) refs_in(r)
  cross join lateral (select public.resolve_card(r) as card_id) k
  cross join lateral (
    select * from public.planning_price(k.card_id) where coalesce(r->>'variant', '') = ''
    union all
    select * from public.printing_price(k.card_id, r->>'variant') where coalesce(r->>'variant', '') <> ''
  ) p
$$;

grant execute on function public.price_printing(text), public.printing_price(uuid, text),
  public.card_prices(jsonb) to anon, authenticated;
