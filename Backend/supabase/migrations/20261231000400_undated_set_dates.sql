-- Release dates of two Japanese promo sets.
--
-- TCGplayer has no date for its catch-all promo groups and sends the current
-- time instead, so these sets looked brand new every day. The import now leaves
-- such dates out (parseGroups in _shared/tcgplayer.ts) and keeps the stored one.
--
-- The cards came out over several years; the date is the first card's.
--  - Pokemon Card Fan Club: Dark Persian, in Fan Club magazine Vol. 3.
--    https://bulbapedia.bulbagarden.net/wiki/Pok%C3%A9mon_Card_Fan_Club
--    https://pokeboon.com/fanclub_darkpersian_promo/
--  - Pokemon Card Design Contest: the six winning Spiky-eared Pichu M.
--    https://bulbapedia.bulbagarden.net/wiki/Spiky-eared_Pichu_M_(Movie_Random_Pack_9)
--    https://pokeboon.com/jp/spiky-earedpichu-televi-kun-promo/
--
-- Gym Challenge (tcgplayer-24202) is left alone: its first cards are from 2003,
-- but no source gives a day or month.
update public.card_sets s
set release_date = d.release_date, updated_at = now()
from (values ('tcgplayer-24204', date '1997-11-18'), ('tcgplayer-24203', date '2009-07-18')) d(tcgdex_id, release_date)
where s.language = 'ja' and s.tcgdex_id = d.tcgdex_id and s.release_date >= '2026-12-01';
