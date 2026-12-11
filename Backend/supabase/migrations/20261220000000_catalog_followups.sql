-- Catalog follow-ups (live check after the 2026-12-11 backfill).
--
--  1. Alternate-art promos numbered "65a" are linked by exact name wherever
--     TCGdex lists them, even when another set in the group scores best
--     (TCGdex's Yellow A Alternate holds 6 of the 12 that stayed unlinked).
--  2. The name + number matcher never touches cards that came from TCGplayer
--     (Jumbo cards, My First Battle and kit extras): they carry their own
--     exact link, and a jumbo "55a" must not take an alternate-art promo's.
--  3. TCGplayer sometimes lists one card twice in a group (the smI starter set
--     lists each deck's cards once per deck). The later listing is kept but
--     hidden: cards.duplicate_of points at the card shown instead. Nothing is
--     deleted, so pages, slots and prices that name either id keep working.

alter table public.cards
  add column if not exists duplicate_of uuid references public.cards (id) on delete set null;

comment on column public.cards.duplicate_of is
  'Another listing of the same card (same set, number, name and printing) that search and set lists show instead.';

-- 3. Within one set, TCGplayer cards with the same printed number, name and
-- printing are one card: the lowest TCGplayer product id is shown, the rest
-- point at it. Cards printed without a number are left alone (vintage sets
-- list several printings by name only). Returns how many cards changed.
create or replace function public.mark_duplicate_cards(target_set uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  changed integer;
begin
  with ranked as (
    select c.id,
           case when c.number <> '' and c.tcgdex_id like 'tcgplayer-%' then
             first_value(c.id) over (
               partition by c.number <> '' and c.tcgdex_id like 'tcgplayer-%', c.number, c.name, c.variant
               order by case when c.provider_ids->>'tcgplayer' ~ '^[0-9]+$' then (c.provider_ids->>'tcgplayer')::bigint end nulls last,
                        c.tcgdex_id)
           end as keeper
    from public.cards c
    where c.set_id = target_set
  ), written as (
    update public.cards k
    set duplicate_of = nullif(r.keeper, k.id), updated_at = now()
    from ranked r
    where k.id = r.id and k.duplicate_of is distinct from nullif(r.keeper, k.id)
    returning 1
  )
  select count(*) into changed from written;
  return changed;
end;
$$;
revoke all on function public.mark_duplicate_cards(uuid) from public, anon, authenticated;
grant execute on function public.mark_duplicate_cards(uuid) to service_role;

-- Every ingest ends here: duplicates are marked before twin pictures and counts.
create or replace function public.refresh_set_coverage(target_set uuid, listed integer default null, total integer default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.mark_duplicate_cards(target_set);
  perform public.borrow_printing_images(target_set);
  insert into public.set_coverage as v (set_id, language, source, our_cards, upstream_listed, upstream_total, missing_image, missing_link, checked_at)
  select s.id, s.language,
         case when s.provider_ids ? 'tcgdex' then 'tcgdex' else 'tcgplayer' end,
         count(c.id),
         listed,
         coalesce(total, case when s.provider_ids ? 'tcgdex' then s.total_cards end),
         count(c.id) filter (where c.image_base is null),
         count(c.id) filter (where coalesce(c.provider_ids->>'tcgplayer', '') = ''),
         now()
  from public.card_sets s
  left join public.cards c on c.set_id = s.id
  where s.id = target_set
  group by s.id
  on conflict (set_id) do update set
    our_cards = excluded.our_cards,
    upstream_listed = coalesce(listed, v.upstream_listed),
    upstream_total = coalesce(excluded.upstream_total, v.upstream_total),
    missing_image = excluded.missing_image,
    missing_link = excluded.missing_link,
    checked_at = now();
end;
$$;
revoke all on function public.refresh_set_coverage(uuid, integer, integer) from public, anon, authenticated;
grant execute on function public.refresh_set_coverage(uuid, integer, integer) to service_role;

-- 1 and 2.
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
           (p->>'name') like '%(%' as labeled
    from jsonb_array_elements(coalesce(payload->'products', '[]'::jsonb)) p
    where coalesce(p->>'number', '') <> '' and coalesce(p->>'name', '') <> ''
      and not (select exact_only from settings)
  ), matches as (
    select c.id as card_id, c.set_id, c.image_base, c.provider_ids, p.product_id, p.image, p.labeled, p.number_key,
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
    select distinct on (m.card_id) m.card_id, m.set_id, m.product_id, m.image, m.image_base, m.provider_ids
    from candidates m
    order by m.card_id, m.exact desc, m.labeled, m.product_id
  ), written as (
    update public.cards k
    set image_base = coalesce(k.image_base, ch.image),
        image_source = case when k.image_base is null and ch.image is not null then 'tcgplayer' else k.image_source end,
        -- A TCGdex-provided link (tcgplayer_printings) is exact; never replace it with a guess.
        provider_ids = case when k.provider_ids ? 'tcgplayer_printings' then k.provider_ids
                            else k.provider_ids || jsonb_build_object('tcgplayer', ch.product_id) end,
        updated_at = now()
    from chosen ch
    where k.id = ch.card_id
      and ((k.image_base is null and ch.image is not null) or k.provider_ids->>'tcgplayer' is null)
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

-- Search and set lists show each card once.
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
    where c.duplicate_of is null
      and (lang is null or c.language = lang)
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

create or replace function public.set_cards(target_set uuid)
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
  where c.set_id = target_set and c.duplicate_of is null
  -- Plain numbers first in numeric order, then subsets like TG01 or SV-P.
  order by (c.number ~ '^[0-9]+$') desc, c.sort_number nulls last, c.number, c.tcgdex_id
  limit 1000
$$;
grant execute on function public.set_cards(uuid) to anon, authenticated;

-- Today's catalog: mark the duplicates and recount every set.
select public.refresh_set_coverage(id) from public.card_sets;
