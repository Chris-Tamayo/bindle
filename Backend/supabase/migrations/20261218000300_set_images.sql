-- Set pictures for the set pickers (owner, 2026-12-10: "anyway to display set
-- images when selecting the set? its kind of hard to remember what a set looks
-- like from just text alone").
--
-- logo_url / symbol_url: TCGdex's set logo and set symbol, without extension
-- (the app adds .png). English only: TCGdex has none for Japanese sets and
-- TCGplayer/tcgcsv publish no set art. Filled by the nightly English price job
-- (ingest_set_images), which already fetches every set's TCGdex record.
-- cover_image: image base of the set's most valuable card (TCGplayer USD
-- market price), else its first card. Every set gets one, so Japanese sets
-- and sets TCGdex has no logo for still show a picture.
alter table public.card_sets
  add column logo_url text,
  add column symbol_url text,
  add column cover_image text;

-- Payload: { language, set, logo?, symbol? }. Only https TCGdex asset URLs are kept.
create or replace function public.ingest_set_images(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  logo text := nullif(payload->>'logo', '');
  symbol text := nullif(payload->>'symbol', '');
  updated integer;
begin
  if logo is not null and logo !~ '^https://assets\.tcgdex\.net/' then logo := null; end if;
  if symbol is not null and symbol !~ '^https://assets\.tcgdex\.net/' then symbol := null; end if;
  update public.card_sets s
  set logo_url = coalesce(logo, s.logo_url), symbol_url = coalesce(symbol, s.symbol_url), updated_at = now()
  where s.language = payload->>'language' and s.tcgdex_id = payload->>'set'
    and (s.logo_url is distinct from coalesce(logo, s.logo_url) or s.symbol_url is distinct from coalesce(symbol, s.symbol_url));
  get diagnostics updated = row_count;
  return updated;
end;
$$;
revoke all on function public.ingest_set_images(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_set_images(jsonb) to service_role;

-- Picks each set's cover card. Run after the nightly price jobs.
create or replace function public.refresh_set_covers()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  updated integer;
begin
  update public.card_sets s set cover_image = pick.image_base
  from (
    select distinct on (k.set_id) k.set_id, k.image_base
    from public.cards k
    left join lateral (
      select max(l.market_price) as price
      from public.latest_prices l
      where l.card_id = k.id and l.source = 'tcgplayer' and l.currency = 'USD'
    ) p on true
    where coalesce(k.image_base, '') <> ''
    order by k.set_id, p.price desc nulls last, k.sort_number nulls last, k.number
  ) pick
  where s.id = pick.set_id and s.cover_image is distinct from pick.image_base;
  get diagnostics updated = row_count;
  return updated;
end;
$$;
revoke all on function public.refresh_set_covers() from public, anon, authenticated;
grant execute on function public.refresh_set_covers() to service_role;

select public.refresh_set_covers();

drop function if exists public.list_card_sets(text);
create function public.list_card_sets(lang text default null)
returns table (
  id uuid, tcgdex_id text, name text, language text, release_date date, total_cards integer,
  logo_url text, symbol_url text, cover_image text
)
language sql
stable
security invoker
set search_path = ''
as $$
  select s.id, s.tcgdex_id, s.name, s.language, s.release_date, s.total_cards, s.logo_url, s.symbol_url, s.cover_image
  from public.card_sets s
  where lang is null or s.language = lang
  order by s.release_date desc nulls last, s.name
$$;
grant execute on function public.list_card_sets(text) to anon, authenticated;

-- Covers follow the night's prices: English prices run 07:00-13:55 UTC.
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron') then
    raise notice 'pg_cron not installed; set cover schedule skipped';
    return;
  end if;
  perform cron.schedule('refresh-set-covers', '30 14 * * *', 'select public.refresh_set_covers()');
end
$outer$;
