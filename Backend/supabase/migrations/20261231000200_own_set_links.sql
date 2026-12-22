-- A card's TCGplayer link comes from its own set, not from a reprint.
--
-- TCGplayer keeps lists of reprints that carry the original card's name and
-- number: League & Championship Cards, World Championship Decks, Prize Pack
-- Series, Deck Exclusives... The name + number match linked a card to whichever
-- group was read first and never changed it, so about 230 English cards linked
-- to a reprint, with its buy link and price history.
--
-- The ingest function now flags those products ("reprint": true; see
-- markReprints in _shared/tcgplayer.ts). A reprint still links a card that has
-- nothing better, marked provider_ids.tcgplayer_reprint, and the card's own set
-- replaces it. Links made before this are marked the next time the reprint's
-- group is read. Links from TCGdex and card_link_overrides are never replaced.
--
-- Payload: { "group": 17674, "exactOnly": false,
--            "products": [ { "productId", "name", "number", "image", "reprint" } ] }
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
