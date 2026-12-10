-- Map every English card to its TCGplayer product, not just the ones missing
-- an image, so TCGplayer price history (tcgcsv archive) and prices can be
-- joined to them.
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
