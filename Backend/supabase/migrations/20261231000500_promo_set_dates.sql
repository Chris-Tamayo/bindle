-- Release dates of 12 more Japanese promo sets that TCGplayer has no date for
-- (see 20261231000400_undated_set_dates.sql). As there, a set collected over
-- several years gets its first card's date. Each date is given by two sources:
--
--  24172 Pikachu and Jigglypuff in "Easily Understand How to Play Pokemon Cards"
--        Bulbapedia Unnumbered_Promotional_cards_(TCG)/1996-2005, pokeboon.com/howtoplay_pikachu-non-glossy_promo/
--  24194 Pikachu and Jigglypuff in CoroCoro Comic, November 1996 issue
--        Bulbapedia Unnumbered_Promotional_cards_(TCG)/1996-2005, pokumon.com/timeline/
--  24195 Mankey in volume 1
--        Bulbapedia Unnumbered_Promotional_cards_(TCG)/1996-2005, pokeboon.com/natta_mankey_promo/
--  24196 the winning Arceus cards
--        Bulbapedia Illustration_contests, pokeboon.com/jp/arceus-elementaryschool3rd-promo/
--  24198 Dunsparce in volume 1
--        Bulbapedia Dunsparce_(Information_Pack_promo), thehobbybin.com (Pokemon Card Information set guide)
--  24199 Victory Ring, first day of Battle Road Spring 2003
--        Bulbapedia Victory_Ring_(Battle_Road_promo), pokumon.com/battle-road-2003/
--  24200 Pikachu, Mew and Mewtwo sheet, first day of the 7th World Hobby Fair
--        Bulbapedia Mew_(WHF_Special_Sheet_promo), pokeboon.com/whf_pikachu_promo/
--  24201 first day of Champion Road 2000
--        pokumon.com/champion-road-2000/, pokeboon.com/jp/promo_event/champion-road-2000/
--  24205 Tropical Wind, first day of the 2004 World Championships
--        pokumon.com/2004-pokemon-world-championships/, alexwilsonnc.github.io/tes/worlds/2004/summary
--  24206, 24207, 24208 Vending Machine cards
--        Bulbapedia Vending_Machine_cards_(TCG), pokumon.com/vending-machine-sheet-1/ (-2/, -3/)
update public.card_sets s
set release_date = d.release_date, updated_at = now()
from (values
  ('tcgplayer-24172', date '1996-11-30'),
  ('tcgplayer-24194', date '1996-10-15'),
  ('tcgplayer-24195', date '1999-05-22'),
  ('tcgplayer-24196', date '2009-07-18'),
  ('tcgplayer-24198', date '2001-01-01'),
  ('tcgplayer-24199', date '2003-03-23'),
  ('tcgplayer-24200', date '1997-12-07'),
  ('tcgplayer-24201', date '2000-01-09'),
  ('tcgplayer-24205', date '2004-08-20'),
  ('tcgplayer-24206', date '1998-03-23'),
  ('tcgplayer-24207', date '1998-06-17'),
  ('tcgplayer-24208', date '1998-11-24')
) d(tcgdex_id, release_date)
where s.language = 'ja' and s.tcgdex_id = d.tcgdex_id and s.release_date >= '2026-12-01';
