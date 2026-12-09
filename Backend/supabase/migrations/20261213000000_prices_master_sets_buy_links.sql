-- Phase 6: prices, master sets, Buy Now links (PRD: Prices, Master sets,
-- Buy Now affiliate links). Wishlist lives on the device in this phase.

-- Prices -----------------------------------------------------------------------
-- Every refresh is kept with its source and timestamp so totals can be
-- explained and stale data detected (PRD: Ingestion, prices).
create table public.price_snapshots (
  id bigint generated always as identity primary key,
  card_id uuid not null references public.cards (id) on delete cascade,
  source text not null check (source in ('tcgplayer', 'cardmarket')),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  -- Printing variant as the provider names it: normal, holofoil, reverse-holofoil...
  variant text not null,
  market_price numeric(12, 2) not null check (market_price > 0),
  low_price numeric(12, 2),
  mid_price numeric(12, 2),
  high_price numeric(12, 2),
  provider_updated_at timestamptz,
  captured_at timestamptz not null default now()
);
create index price_snapshots_card on public.price_snapshots (card_id, source, variant, captured_at desc);

-- Latest price per card, source and variant, for fast page totals.
create table public.latest_prices (
  card_id uuid not null references public.cards (id) on delete cascade,
  source text not null,
  variant text not null,
  currency text not null,
  market_price numeric(12, 2) not null,
  low_price numeric(12, 2),
  provider_updated_at timestamptz,
  captured_at timestamptz not null,
  primary key (card_id, source, variant)
);

alter table public.price_snapshots enable row level security;
alter table public.latest_prices enable row level security;
create policy "Prices are public" on public.latest_prices for select to anon, authenticated using (true);
grant select on public.latest_prices to anon, authenticated;
grant all on public.price_snapshots, public.latest_prices to service_role;

-- Payload: { language, set, cards: [ { tcgdexId, rarity?, prices: [
--   { source, currency, variant, market, low?, mid?, high?, updated? } ] } ] }
-- A card with no prices this time keeps its last known ones.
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

-- The card a device-side reference points at: catalog id, or TCGdex id + language.
create or replace function public.resolve_card(ref jsonb)
returns uuid
language sql
stable
set search_path = ''
as $$
  select c.id from public.cards c
  where c.id::text = ref->>'id'
     or (c.tcgdex_id = coalesce(ref->>'tcgdexId', ref->>'id') and c.language = ref->>'language')
  limit 1
$$;

-- Planning price for a card: TCGplayer USD market price of its main printing.
-- MVP totals are USD only and never mix currencies (PRD: Calculation rules).
-- Reverse holos are a different printing and are never substituted.
create or replace function public.planning_price(card uuid)
returns table (variant text, currency text, market_price numeric, provider_updated_at timestamptz, captured_at timestamptz)
language sql
stable
set search_path = ''
as $$
  select l.variant, l.currency, l.market_price, l.provider_updated_at, l.captured_at
  from public.latest_prices l
  where l.card_id = card and l.source = 'tcgplayer' and l.currency = 'USD'
    and l.variant not ilike '%reverse%'
  order by case l.variant
             when 'normal' then 0 when 'holofoil' then 1 when 'holo' then 1
             when 'unlimited' then 2 when 'unlimitedHolofoil' then 2
             else 3 end,
           l.market_price
  limit 1
$$;

-- Prices for a list of device cards: [{ key, id?, tcgdexId?, language }]
-- -> [{ key, cardId, variant, currency, marketPrice, updatedAt }]. Cards with
-- no price are simply absent; the app shows "No price data", never $0.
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
  cross join lateral public.planning_price(k.card_id) p
$$;

-- Every latest price of one card for the card detail screen, all sources and variants.
create or replace function public.card_price_detail(ref jsonb)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'source', l.source, 'variant', l.variant, 'currency', l.currency, 'marketPrice', l.market_price,
    'lowPrice', l.low_price, 'updatedAt', coalesce(l.provider_updated_at, l.captured_at))
    order by l.source desc, l.variant), '[]'::jsonb)
  from public.latest_prices l
  where l.card_id = public.resolve_card(ref)
$$;

grant execute on function public.resolve_card(jsonb), public.planning_price(uuid),
  public.card_prices(jsonb), public.card_price_detail(jsonb) to anon, authenticated;

-- Master sets --------------------------------------------------------------------
-- A set's cards in set order. Japanese sets are their own records with their
-- own numbering (PRD: Master sets). Variants (reverse holos) aren't in the
-- catalog yet, so a master set is the main set; the app labels it that way.
create or replace function public.set_cards(target_set uuid)
returns table (
  id uuid, tcgdex_id text, name text, number text, language text, rarity text, image_base text,
  set_name text, set_total integer
)
language sql
stable
security invoker
set search_path = ''
as $$
  select c.id, c.tcgdex_id, c.name, c.number, c.language, c.rarity, c.image_base, s.name, s.total_cards
  from public.cards c join public.card_sets s on s.id = c.set_id
  where c.set_id = target_set
  -- Plain numbers first in numeric order, then subsets like TG01 or SV-P.
  order by (c.number ~ '^[0-9]+$') desc, c.sort_number nulls last, c.number, c.tcgdex_id
  limit 1000
$$;
grant execute on function public.set_cards(uuid) to anon, authenticated;

-- Buy Now ------------------------------------------------------------------------
-- Partner IDs and tracking never live in the app or this repository (PRD:
-- Rules). Each program's link template is set per environment by the
-- service role, e.g. an Impact wrapper 'https://tcgplayer.pxf.io/c/.../...?u={url_encoded}'
-- or eBay 'https://...{url}&campid=...'. A missing or disabled program means
-- plain marketplace links with no affiliate label; a rejected program can be
-- switched off without an app release.
create table public.affiliate_programs (
  provider text primary key check (provider in ('tcgplayer', 'ebay')),
  enabled boolean not null default false,
  link_template text not null check (link_template like '%{url%}%'),
  updated_at timestamptz not null default now()
);
alter table public.affiliate_programs enable row level security;
grant all on public.affiliate_programs to service_role;

create table public.buy_link_clicks (
  id bigint generated always as identity primary key,
  provider text not null,
  card_id uuid references public.cards (id) on delete set null,
  is_affiliate boolean not null,
  created_at timestamptz not null default now()
);
alter table public.buy_link_clicks enable row level security;
grant all on public.buy_link_clicks to service_role;

create or replace function public.url_encode(value text)
returns text
language plpgsql
immutable
strict
set search_path = ''
as $$
declare
  bytes bytea := convert_to(value, 'UTF8');
  result text := '';
  b integer;
begin
  for i in 0 .. length(bytes) - 1 loop
    b := get_byte(bytes, i);
    if (b between 48 and 57) or (b between 65 and 90) or (b between 97 and 122) or b in (45, 46, 95, 126) then
      result := result || chr(b);
    else
      result := result || '%' || upper(lpad(to_hex(b), 2, '0'));
    end if;
  end loop;
  return result;
end;
$$;

-- Wraps a marketplace URL with the provider's affiliate template, if enabled.
create or replace function public.affiliate_wrap(provider_name text, plain_url text, out url text, out is_affiliate boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  template text;
begin
  select a.link_template into template from public.affiliate_programs a
   where a.provider = provider_name and a.enabled;
  if template is null then
    url := plain_url;
    is_affiliate := false;
  else
    url := replace(replace(template, '{url_encoded}', public.url_encode(plain_url)), '{url}', plain_url);
    is_affiliate := true;
  end if;
end;
$$;
revoke all on function public.affiliate_wrap(text, text) from public, anon, authenticated;

-- Buy links for one card: [{ provider, label, url, isAffiliate }].
-- TCGplayer only when it has a listing price for the card (never invent a
-- listing); eBay as a search for name + set + number (+ "Japanese").
-- Links don't depend on ranking and ranking never reads them.
create or replace function public.buy_links(ref jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  card public.cards;
  set_name text;
  query text;
  links jsonb := '[]'::jsonb;
  wrapped record;
begin
  select * into card from public.cards where id = public.resolve_card(ref);
  if not found then return links; end if;
  select s.name into set_name from public.card_sets s where s.id = card.set_id;

  if exists (select 1 from public.latest_prices l where l.card_id = card.id and l.source = 'tcgplayer') then
    query := concat_ws(' ', card.name, set_name, card.number);
    select * into wrapped from public.affiliate_wrap('tcgplayer',
      'https://www.tcgplayer.com/search/pokemon/product?productLineName=pokemon&q=' || public.url_encode(query));
    links := links || jsonb_build_object('provider', 'tcgplayer', 'label', 'Buy on TCGplayer',
                                         'url', wrapped.url, 'isAffiliate', wrapped.is_affiliate);
  end if;

  query := concat_ws(' ', card.name, set_name, '#' || card.number, case when card.language = 'ja' then 'Japanese' end, 'pokemon card');
  select * into wrapped from public.affiliate_wrap('ebay',
    'https://www.ebay.com/sch/i.html?_nkw=' || public.url_encode(query));
  links := links || jsonb_build_object('provider', 'ebay', 'label', 'Buy on eBay',
                                       'url', wrapped.url, 'isAffiliate', wrapped.is_affiliate);
  return links;
end;
$$;

-- Counted for reporting only; no user id is stored (PRD: track clicks
-- server-side, don't track users across marketplaces).
create or replace function public.record_buy_click(provider_name text, ref jsonb, affiliate boolean default false)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.buy_link_clicks (provider, card_id, is_affiliate)
  select provider_name, public.resolve_card(ref), affiliate
  where provider_name in ('tcgplayer', 'ebay')
$$;

grant execute on function public.buy_links(jsonb), public.record_buy_click(text, jsonb, boolean) to anon, authenticated;
