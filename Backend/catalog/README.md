# Verified set facts

`verified-sets.csv` lists every set in the catalog with its series and release
date, and where each was checked. An empty value means it isn't confirmed; it is
never a guess.

A release date is written exactly as far as it is known, and `date_precision`
says the same: `2003-06-18` (day), `2004-09` (month), `1999` (year) or empty
(none). The database stores a month or year as its first day and says so in
`card_sets.release_date_precision`. There, an empty precision with a date means
an import set it and nobody has checked it.

- **An exact day** needs an official source (pokemon-card.com, pokemon.com, a
  press release) or two independent ones that agree. When sources disagree on
  the day, only the month is recorded, with a note.
- **English sets** use the US date, or the first country when the US had none.
- **Promos collected over years** use the first card's date.
- **Subsets** (Trainer Gallery, Shiny Vault, ...) use their main set's date.

`Backend/scripts/verify-sets.py` compares the live database with the file.

The values are fixed; only a month or year can still become an exact day. The
database holds the same values in `public.verified_sets`, where a trigger refuses
to change or remove one, and another trigger on `card_sets` makes them win over
what TCGdex and TCGplayer send. `Backend/tests/99_verified_sets_test.sql` checks that the file and the
table are the same.

To add a set or fill in an empty value, add it to the file with its source and to
`public.verified_sets` in a new migration. If a source turns out to be wrong,
the migration has to disable the `verified_sets_fixed` trigger to correct it.
