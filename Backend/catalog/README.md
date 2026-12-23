# Verified set facts

`verified-sets.csv` lists every set in the catalog with the series we checked
and where it was checked. An empty value means it isn't confirmed; it is never a
guess or a placeholder.

The values are fixed. The database holds the same values in
`public.verified_sets`, where a trigger refuses to change or remove one, and
another trigger on `card_sets` makes them win over what TCGdex and TCGplayer
send. `Backend/tests/99_verified_sets_test.sql` checks that the file and the
table are the same.

To add a set or fill in an empty value, add it to the file with its source and to
`public.verified_sets` in a new migration. If a source turns out to be wrong,
the migration has to disable the `verified_sets_fixed` trigger to correct it.
