-- One-off, run once after the TCGplayer Japanese catalog is loaded
-- (scripts/ingest-tcgplayer.sh ja):
--   supabase db query --remote -f Backend/scripts/retire-tcgdex-japanese.sql
-- Relinks binder slots from old TCGdex Japanese cards to the TCGplayer card
-- with the same set code ("SV2a" = "SV2a: Pokemon Card 151") and number, then
-- deletes the old TCGdex Japanese sets and cards. Slots with no match keep
-- their saved card snapshot (card_id is set to null by the foreign key).
begin;

create temp table relink on commit drop as
select distinct on (sl.id) sl.id as slot_id, n.id as card_id, n.tcgdex_id, n.name, n.number, n.rarity, n.image_base, ns.name as set_name
from public.slots sl
join public.cards o on o.id = sl.card_id and o.language = 'ja' and o.tcgdex_id not like 'tcgplayer-%'
join public.card_sets os on os.id = o.set_id
join public.card_sets ns on ns.language = 'ja' and ns.tcgdex_id like 'tcgplayer-%'
  and upper(trim(split_part(ns.name, ':', 1))) = upper(os.tcgdex_id)
join public.cards n on n.set_id = ns.id and public.card_number_key(n.number) = public.card_number_key(o.number)
order by sl.id, n.tcgdex_id;

update public.slots sl
set card_id = r.card_id,
    card_snapshot = sl.card_snapshot || jsonb_strip_nulls(jsonb_build_object(
      'id', r.card_id::text, 'tcgdexId', r.tcgdex_id, 'name', r.name, 'setName', r.set_name,
      'number', r.number, 'rarity', r.rarity, 'imageBase', r.image_base)),
    updated_at = now()
from relink r
where sl.id = r.slot_id;

select
  (select count(*) from relink) as slots_relinked,
  (select count(*) from public.slots sl join public.cards c on c.id = sl.card_id
    where c.language = 'ja' and c.tcgdex_id not like 'tcgplayer-%') as slots_left_on_snapshot,
  (select count(*) from public.card_sets where language = 'ja' and tcgdex_id not like 'tcgplayer-%') as sets_deleted,
  (select count(*) from public.cards where language = 'ja' and tcgdex_id not like 'tcgplayer-%') as cards_deleted;

delete from public.card_sets where language = 'ja' and tcgdex_id not like 'tcgplayer-%';

commit;
