-- Sets of reprints added from CardCorpus: how imports, prices and search treat them.
-- The cards themselves are in 20261231003100.
--
-- To undo: restore fill_card_images from 20261231000300 and search_cards from
-- 20261231001500, and drop function public.ingest_linked_prices.

-- 1. Matching pictures and links by name and number --------------------------
-- Added cards already have their own picture and exact TCGplayer link. Matching
-- them would link a stamped reprint to the original, or make a set of reprints
-- look like the best home for a group. Only the two cardcorpus lines are new.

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
    and k.tcgdex_id not like 'cardcorpus-%'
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
     -- Cards that came from TCGplayer (extras) or CardCorpus carry their own exact link.
     and c.tcgdex_id not like 'tcgplayer-%'
     and c.tcgdex_id not like 'cardcorpus-%'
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


-- 2. Prices for added cards --------------------------------------------------
-- An added card's TCGplayer product is in provider_ids, not in its id. Two
-- Prize Packs with the same card share one product, so one price can fill both.

create function public.ingest_linked_prices(payload jsonb)
returns integer
language sql
security definer
set search_path = ''
as $$
  select public.ingest_card_prices(payload || jsonb_build_object('cards', coalesce((
    select jsonb_agg(c || jsonb_build_object('tcgdexId', k.tcgdex_id))
    from jsonb_array_elements(coalesce(payload->'cards', '[]'::jsonb)) c
    join public.cards k
      on k.language = payload->>'language'
     and k.tcgdex_id like 'cardcorpus-%'
     and 'tcgplayer-' || (k.provider_ids->>'tcgplayer') = c->>'tcgdexId'
  ), '[]'::jsonb)));
$$;
revoke all on function public.ingest_linked_prices(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_linked_prices(jsonb) to service_role;

-- 3. Search ------------------------------------------------------------------
-- Nearly 3,000 tournament reprints share a name with a regular card.
-- Load pg_trgm before the function's SET clauses name its settings, as in
-- 20261222000000.
select extensions.similarity('', '');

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
  name_ja text,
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
set pg_trgm.similarity_threshold = 0.3
set pg_trgm.word_similarity_threshold = 0.45
as $$
  with q as (
    select public.normalize_search_text(query) as nq,
           array_remove(regexp_split_to_array(public.normalize_search_text(query), ' '), '') as terms,
           least(greatest(page_size, 1), 100) + greatest(page_offset, 0) as wanted
  ), browse as (
    -- Nothing typed: a whole set, or everything, in set order.
    select e.id, 0::real as score from public.cards e, q
    where e.duplicate_of is null
      and (lang is null or e.language = lang)
      and (set_filter is null or e.set_id = set_filter)
      and q.nq = ''
  ), words as (
    -- Every word starts a word of the card's name, set or number. The first
    -- four words narrow through the index; the regex checks all of them.
    select e.id,
           (case
              when e.normalized_name = q.nq then 3
              when e.name_ja is not null and replace(public.normalize_search_text(e.name_ja), ' ', '') = replace(q.nq, ' ', '') then 3
              when e.normalized_name like q.nq || '%' then 2
              when e.name_ja is not null and replace(public.normalize_search_text(e.name_ja), ' ', '') like replace(q.nq, ' ', '') || '%' then 2
              else 1 + extensions.similarity(e.normalized_name, q.nq)
            end)::real as score
    from public.cards e, q
    where e.duplicate_of is null
      and (lang is null or e.language = lang)
      and (set_filter is null or e.set_id = set_filter)
      and q.nq <> ''
      and e.search_text like '%' || coalesce(q.terms[1], '') || '%'
      and e.search_text like '%' || coalesce(q.terms[2], '') || '%'
      and e.search_text like '%' || coalesce(q.terms[3], '') || '%'
      and e.search_text like '%' || coalesce(q.terms[4], '') || '%'
      and not exists (select 1 from unnest(q.terms) as t where e.search_text !~ ('(^| )' || t))
  ), fuzzy as (
    -- Typos and near misses, only when the word matches don't fill the page.
    select e.id,
           greatest(extensions.similarity(e.normalized_name, q.nq), extensions.word_similarity(q.nq, e.normalized_name))::real as score
    from public.cards e, q
    where e.duplicate_of is null
      and (lang is null or e.language = lang)
      and (set_filter is null or e.set_id = set_filter)
      and q.nq <> ''
      and (select count(*) from words) < q.wanted
      and (
        (e.normalized_name operator(extensions.%) q.nq and extensions.similarity(e.normalized_name, q.nq) > 0.3)
        or (q.nq operator(extensions.<%) e.normalized_name and extensions.word_similarity(q.nq, e.normalized_name) > 0.45)
      )
      and not exists (select 1 from words w where w.id = e.id)
  ), hits as (
    select * from browse
    union all select * from words
    union all select * from fuzzy
  )
  select c.id, c.tcgdex_id, c.name, c.name_ja, c.number, c.language, c.rarity, c.image_base,
         c.set_id, s.name, s.release_date, h.score
  from hits h
  join public.cards c on c.id = h.id
  join public.card_sets s on s.id = c.set_id
  order by h.score desc,
           -- Tournament reprints come after the cards they copy.
           coalesce(s.series_name in ('World Championship Decks', 'Play! Pokémon Prize Packs'), false),
           s.release_date desc nulls last, c.sort_number nulls last, c.number
  limit least(greatest(page_size, 1), 100)
  offset greatest(page_offset, 0)
$$;

