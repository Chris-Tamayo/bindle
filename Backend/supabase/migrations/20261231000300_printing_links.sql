-- The rest of 20261231000200_own_set_links.sql: cards TCGdex links itself.
--
-- TCGdex names a TCGplayer product for every printing of a card
-- (provider_ids.tcgplayer_printings), and the main link was always "normal".
-- For 54 holo cards the "normal" printing is a non-holo copy from a theme deck,
-- which TCGplayer keeps in a list of reprints, so they had its buy link and
-- price history. The main link now skips known reprints when another printing
-- isn't one.

-- Products flagged as reprints so far (markReprints in _shared/tcgplayer.ts).
create table public.tcgplayer_reprints (
  product_id bigint primary key
);
alter table public.tcgplayer_reprints enable row level security;
revoke all on public.tcgplayer_reprints from public, anon, authenticated;
grant all on public.tcgplayer_reprints to service_role;

-- { "normal": 125039, "holo": 83586, "reverse": 83586 } -> the product to link:
-- normal, then holo, then reverse, with reprints last.
create function public.main_tcgplayer_link(printings jsonb)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select e.product
  from jsonb_each(printings) e(printing, product)
  order by exists (select 1 from public.tcgplayer_reprints r where r.product_id::text = e.product#>>'{}'),
           case e.printing when 'normal' then 0 when 'holo' then 1 when 'reverse' then 2 else 3 end,
           e.printing
  limit 1
$$;
revoke all on function public.main_tcgplayer_link(jsonb) from public, anon, authenticated;
grant execute on function public.main_tcgplayer_link(jsonb) to service_role;

-- As before, plus TCGdex's "Heat Factory ◇" = TCGplayer's "Heat Factory Prism Star".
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
             replace(replace(replace(replace(coalesce(name, ''), '☆', ' Star'), '♀', ' F'), '♂', ' M'), '◇', ' Prism Star'),
             '^\s*δ\s*', 'Delta '), '\s*δ', '', 'g') as n
  ) spelled
$$;

-- As before, with the main link from main_tcgplayer_link.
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
  set provider_ids = (k.provider_ids - 'tcgplayer_reprint') || jsonb_build_object(
        'tcgplayer', public.main_tcgplayer_link(c->'tcgplayerIds'),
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

-- As before, plus the two steps at the top: remember reprints, and move the
-- main link of a card TCGdex links off them.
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
  insert into public.tcgplayer_reprints (product_id)
  select distinct (p->>'productId')::bigint
  from jsonb_array_elements(coalesce(payload->'products', '[]'::jsonb)) p
  where (p->>'reprint')::boolean
  on conflict do nothing;

  -- TCGdex names every printing's product, so the card's own is among them.
  update public.cards k
  set provider_ids = k.provider_ids || jsonb_build_object('tcgplayer', public.main_tcgplayer_link(k.provider_ids->'tcgplayer_printings')),
      updated_at = now()
  from jsonb_array_elements(coalesce(payload->'products', '[]'::jsonb)) p
  where (p->>'reprint')::boolean
    and k.language = 'en'
    and k.provider_ids->>'tcgplayer' = p->>'productId'
    and k.provider_ids ? 'tcgplayer_printings'
    and k.provider_ids->'tcgplayer' is distinct from public.main_tcgplayer_link(k.provider_ids->'tcgplayer_printings');

  -- Guessed links to a reprint, made before the card's own set was read.
  update public.cards k
  set provider_ids = k.provider_ids || '{"tcgplayer_reprint": true}'::jsonb, updated_at = now()
  from jsonb_array_elements(coalesce(payload->'products', '[]'::jsonb)) p
  where (p->>'reprint')::boolean
    and k.language = 'en'
    and k.provider_ids->>'tcgplayer' = p->>'productId'
    and k.tcgdex_id not like 'tcgplayer-%'
    and not (k.provider_ids ? 'tcgplayer_printings')
    and not (k.provider_ids ? 'tcgplayer_reprint')
    and not exists (select 1 from public.card_link_overrides o where o.tcgplayer_id::text = p->>'productId');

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
           (p->>'name') like '%(%' as labeled,
           coalesce((p->>'reprint')::boolean, false) as reprint
    from jsonb_array_elements(coalesce(payload->'products', '[]'::jsonb)) p
    where coalesce(p->>'number', '') <> '' and coalesce(p->>'name', '') <> ''
      and not (select exact_only from settings)
  ), matches as (
    select c.id as card_id, c.set_id, c.image_base, c.provider_ids, p.product_id, p.image, p.labeled, p.reprint, p.number_key,
           (public.card_name_key(c.name) = p.name_key) as exact
    from products p
    join public.cards c
      on c.language = 'en'
     -- Cards that came from TCGplayer (extras) carry their own exact link.
     and c.tcgdex_id not like 'tcgplayer-%'
     and c.duplicate_of is null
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
    union all
    -- A letter-suffixed number ("65a", the alternate-art promos) with the exact
    -- name is the same card wherever TCGdex lists it, even when another set in
    -- the group scores best (TCGdex's Yellow A Alternate holds some of them).
    select m.* from matches m
    where m.exact and m.number_key ~ '^[0-9]+[A-Z]$'
  ), chosen as (
    -- The plain printing ("Pikachu - 025/165") over labeled ones ("(Cosmos Holo)", "(Pokemon Center)").
    select distinct on (m.card_id) m.card_id, m.set_id, m.product_id, m.image, m.image_base, m.reprint,
           -- A TCGdex-provided link (tcgplayer_printings) is exact; never replace it with a guess.
           -- A guess is only replaced when it is a reprint and this is the card's own set.
           not (m.provider_ids ? 'tcgplayer_printings')
             and (m.provider_ids->>'tcgplayer' is null
                  or (m.provider_ids ? 'tcgplayer_reprint' and m.exact and not m.reprint)) as relink,
           m.image_base = 'https://tcgplayer-cdn.tcgplayer.com/product/' || (m.provider_ids->>'tcgplayer') as shows_link
    from candidates m
    order by m.card_id, m.exact desc, m.reprint, m.labeled, m.product_id
  ), written as (
    update public.cards k
    -- The picture of a replaced link goes with it.
    set image_base = case when ch.relink and ch.shows_link then coalesce(ch.image, k.image_base)
                          else coalesce(k.image_base, ch.image) end,
        image_source = case when k.image_base is null and ch.image is not null then 'tcgplayer' else k.image_source end,
        provider_ids = case when not ch.relink then k.provider_ids
                            else (k.provider_ids - 'tcgplayer_reprint') || jsonb_build_object('tcgplayer', ch.product_id)
                                 || case when ch.reprint then '{"tcgplayer_reprint": true}'::jsonb else '{}'::jsonb end end,
        updated_at = now()
    from chosen ch
    where k.id = ch.card_id
      and ((k.image_base is null and ch.image is not null) or ch.relink)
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
