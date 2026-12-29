-- Super Scoop Up is card 028 of Trading Card Game Classic's Charizard deck
-- (CLC), but TCGplayer files it among the Blastoise deck's products, so
-- 20261231003400 listed it there. The nightly import sends the same order
-- (`also` in ENGLISH_EXTRA_GROUPS).
-- To undo: set sort_number = 328.
update public.cards c
set sort_number = 228, updated_at = now()
from public.card_sets s
where s.id = c.set_id and s.language = 'en' and s.tcgdex_id = 'tcgplayer-23323'
  and c.provider_ids->>'tcgplayer' = '528028';
