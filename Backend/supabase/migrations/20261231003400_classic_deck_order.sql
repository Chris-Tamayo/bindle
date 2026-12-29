-- Trading Card Game Classic holds three decks that each number their cards from
-- 001, so sorting by number mixed them. List it deck by deck: Venusaur (CLV),
-- Charizard (CLC), Blastoise (CLB). The nightly import sends the same order
-- (`decks` in ENGLISH_EXTRA_GROUPS).
-- To undo: set sort_number = public.card_sort_number(number) for this set and
-- remove `decks` from the group.
update public.cards c
set sort_number = 100 * case
      when c.name like '%(CLV)%' then 1
      when c.name like '%(CLC)%' then 2
      when c.name like '%(CLB)%' then 3
      when (c.provider_ids->>'tcgplayer')::bigint < 527936 then 1
      when (c.provider_ids->>'tcgplayer')::bigint < 527985 then 2
      else 3 end + public.card_sort_number(c.number),
    updated_at = now()
from public.card_sets s
where s.id = c.set_id and s.language = 'en' and s.tcgdex_id = 'tcgplayer-23323';
