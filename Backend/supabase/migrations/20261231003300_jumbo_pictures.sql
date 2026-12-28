-- Pictures for four jumbo cards, from the regular card with the same number and art.
-- To undo: set picture to null in card_facts for these ids.
insert into public.card_facts as f (language, tcgdex_id, artist, picture) values
  ('en', 'tcgplayer-537979', '5ban Graphics', 'abc18270da223d3bb1cdae6c12af1aa2'),
  ('en', 'tcgplayer-537976', '5ban Graphics', 'a9c0c9792e9f06720f84cab19a658087'),
  ('en', 'tcgplayer-537977', '5ban Graphics', '74b0721f31ead839879c923a0ea19c5d'),
  ('en', 'tcgplayer-537592', 'takuyoa', 'ba8753fc5ce7ea2a589c5a058635f2f3')
on conflict (language, tcgdex_id) do update set
  artist = coalesce(f.artist, excluded.artist), picture = coalesce(f.picture, excluded.picture);
