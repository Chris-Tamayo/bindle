-- TCGdex links every printing of a card to its exact TCGplayer product
-- (variants_detailed[].thirdParty.tcgplayer). The price job now sends those
-- ids and ingest_card_prices stores them: provider_ids.tcgplayer (the main
-- printing) and provider_ids.tcgplayer_printings ({ "normal": 610356,
-- "reverse-pokeball": 610536, ... }). They override the name + number match.

-- Payload: { language, set, cards: [ { tcgdexId, rarity?, variants?, tcgplayerIds?, prices: [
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

  -- TCGdex's own link from each printing to its TCGplayer product. It replaces
  -- the name + number match from fill_card_images, which can't tell reprint
  -- collections (30th Classic Collection) apart.
  update public.cards k
  set provider_ids = k.provider_ids || jsonb_build_object(
        'tcgplayer', coalesce(c->'tcgplayerIds'->'normal', c->'tcgplayerIds'->'holo',
                              (select v from jsonb_each(c->'tcgplayerIds') e(n, v) order by n limit 1)),
        'tcgplayer_printings', c->'tcgplayerIds'),
      updated_at = now()
  from jsonb_array_elements(coalesce(payload->'cards', '[]'::jsonb)) c
  where k.language = lang and k.tcgdex_id = c->>'tcgdexId'
    and jsonb_typeof(c->'tcgplayerIds') = 'object' and c->'tcgplayerIds' <> '{}'::jsonb
    and k.provider_ids->'tcgplayer_printings' is distinct from c->'tcgplayerIds';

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

-- fill_card_images keeps a TCGdex-provided link and only adds a guessed one
-- where TCGdex has none.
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
        -- A TCGdex-provided link (tcgplayer_printings) is exact; never replace it with a guess.
        provider_ids = case when k.provider_ids ? 'tcgplayer_printings' then k.provider_ids
                            else k.provider_ids || jsonb_build_object('tcgplayer', ch.product_id) end,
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
