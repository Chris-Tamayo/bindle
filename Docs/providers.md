# Providers

Record terms, costs, limits and attribution for every external provider.
Do not invent terms: anything marked **verify** must be checked against the
provider's current documentation and filled in before launch.

## TCGdex — card catalog and images (decided)

| | |
|---|---|
| Use | Card and set catalog, card images, embedded price snapshot |
| API | `https://api.tcgdex.net/v2/{lang}/...` (e.g. `/v2/en/sets`, `/v2/ja/sets`) |
| Auth / key | None |
| Cost | $0 |
| License | MIT for the database compilation. Keep the MIT copyright and licence notice with redistributed data. |
| Artwork | Not covered by MIT. © Nintendo / Creatures / GAME FREAK. Thumbnails for identification only; no full-res download, share, print or proxies. |
| Images | Append `/low.webp` (245x337) for grids, `/high.webp` (600x825) for card detail only. |
| Digital-only data | TCGdex includes the Pokémon TCG Pocket phone game as series `tcgp`. Never ingested (physical cards only). |
| SLA | None (community maintained). Ingest daily into our DB; the app never calls TCGdex at request time. |
| Rate limits | **verify** before the ingestion job ships (Phase 2) |
| Image-use terms | **verify** in Phase 0 / before Phase 2 and record here |

## TCGplayer catalog via tcgcsv.com — Japanese cards, missing English images (decided)

| | |
|---|---|
| Use | Japanese catalog (sets, cards, images, USD prices); images for English cards TCGdex lacks |
| API | `https://tcgcsv.com/tcgplayer/{category}/groups`, `/{category}/{groupId}/products`, `/prices`. Category 3 = Pokemon, 85 = Pokemon Japan |
| Auth / key | None |
| Cost | $0 |
| Terms | tcgcsv FAQ: "permission is implicit"; send an identifiable User-Agent and pause ~0.25 s between requests. Data refreshes daily at ~20:00 UTC |
| Why for Japanese | TCGdex Japanese had Japanese-script or lowercase romanized names, Japanese set names, 70% of cards without images and 74 empty sets. TCGplayer Japan has English card and set names ("M7: Aura Seeker"), an image for every card and USD prices |
| Images | `https://tcgplayer-cdn.tcgplayer.com/product/{productId}` + `_400w.jpg` (grids) or `_in_1000x1000.jpg` (detail, ~716x1000). Stored as `cards.image_base`; the app picks the suffix. Same artwork terms as TCGdex: identification only |
| IDs | Japanese sets and cards use `tcgplayer-{groupId}` / `tcgplayer-{productId}` in the `tcgdex_id` column, and `provider_ids.tcgplayer` |
| Fallback if tcgcsv goes away | TCGplayer's own API is closed to new developers ("We are no longer granting new API access", docs.tcgplayer.com, checked 2026-12-10). Paid resellers of TCGplayer data: Pokemon Price Tracker ($9.99/mo includes Japanese data and images; commercial-use licence only on the $99/mo Business plan), Scrydex (paid). Switching means replacing `_shared/tcgplayer.ts` fetching/parsing only; DB functions and the app stay |
| Price history | Daily archive since 2024-02-08: `https://tcgcsv.com/archive/tcgplayer/prices-YYYY-MM-DD.ppmd.7z` (7z; `{date}/{category}/{group}/prices`). `scripts/backfill-price-history.py` loads the 1st of each month (free plan; `--every 7` on Pro) into `price_history` through `import_price_history`, matched by `provider_ids.tcgplayer`. History rows never change `latest_prices` |
| Japanese prices | Every Japanese group's `/prices` nightly, 07:00-08:55 UTC in 24 slots of 25 groups (`ingest-tcgplayer?prices=1`) |
| Matching (English images) | A group's products are matched to our cards by printed number and name; a group only fills a set where most of its products line up, so a shared name + number never pulls an image from the wrong set. The same pass records `provider_ids.tcgplayer` on every matched English card (for price history), keeping its TCGdex image. TCGdex's own link wins when present: the price job stores `variants_detailed[].thirdParty.tcgplayer` per printing (`provider_ids.tcgplayer_printings`), which also covers reprint sets like 30th Classic Collection where TCGplayer uses the original numbers |

## CardCorpus — artists and gaps (decided 2026-12-28)

| | |
|---|---|
| Use | Artist of nearly every card, plus the rarities, Japanese names and pictures TCGdex and TCGplayer don't have. Looked up once into `card_facts` (migration `20261231002800`); the app and the nightly jobs don't call it |
| Added cards | 457 promos no other source lists, ids `cardcorpus-…` (migration `20261231002900`). They don't count in a set's coverage. Another 4,070 cards fill in reprint sets, decks and Prize Packs (migration `20261231003100`); where TCGplayer sells the same card, `provider_ids.tcgplayer` links it and `ingest-tcgplayer?linked=1` prices it nightly |
| Cost / key | $0, none |
| License | Data: CC BY 4.0, credited in Settings > About. Pictures are **not** covered by the license |
| Images | `https://img.cardcorpus.com/s1/{240,480,960}/{id}.avif`, linked and not copied. Stored as `https://img.cardcorpus.com/s1/{id}`; the app adds the width. Chris approved using them on 2026-12-28, knowing the license doesn't cover them |
| Undo | Steps at the top of the migration. One wrong picture: set `card_facts.picture` to null. A wrong or dead picture from an import: put its address in `card_facts.dead_image` |

## Set pictures — pokemon.com and pokemon-card.com (decided 2026-12-15)

The owner asked for the official pictures: pokemon.com's expansion logos for
English sets, pokemon-card.com's booster packs for Japanese ones (the closest
official equivalent; pokemon-card.com has no logo list). Both come from the
JSON feeds those pages load, are copied once into our own storage
(`sync-set-images`, weekly) rather than hotlinked, and are only shown as the
set's picture in set lists, under the app's unofficial-fan-app notice.
TCGdex logos and cover cards stay as the fallback. See Backend/README.md.

## Prices — TCGdex embedded snapshot (MVP)

TCGplayer USD and Cardmarket EUR values inside TCGdex card responses.
USD by default, EUR only as a labeled fallback, never mixed in one total.
Only single-card responses carry prices, so the job fetches each card of a
set (6 in parallel). Every English set refreshes every night: the job runs
every 5 minutes from 07:00 to 13:55 UTC, 3 sets per run (84 runs, room for
252 sets). Every refresh is kept in `price_snapshots` with source and
timestamp, which builds a daily price history.
Paid aggregator (JustTCG, Pokemon Price Tracker) only if history,
per-condition or graded prices are needed later.

## Affiliate (Phase 6, apply before launch)

| Program | Status | Rate | Window | Payout | Disclosure |
|---|---|---|---|---|---|
| TCGplayer via Impact | **not applied** | **verify in Impact** | 48h first click (per PRD) | 45 days after month end | "Affiliate link — price to you does not change" |
| eBay Partner Network | **not applied** | 3% collectibles (per PRD, verify) | 24h Buy It Now | Monthly, $10 min | same |

Partner IDs never go in the app or this repository. Once approved, set them
per environment in the `affiliate_programs` table with the service role, e.g.

```sql
insert into affiliate_programs (provider, enabled, link_template) values
  ('tcgplayer', true, 'https://tcgplayer.pxf.io/c/<id>/<ad>/<campaign>?u={url_encoded}'),
  ('ebay', true, '{url}&mkcid=1&mkrid=711-53200-19255-0&siteid=0&campid=<campaign>&toolid=10001&mkevt=1');
```

Until then Buy Now opens plain marketplace links with no affiliate label.
Setting `enabled = false` hides tracking immediately, with no app release.
TCGdex doesn't provide TCGplayer product IDs, so TCGplayer links are a search
for name + set + number; the button only shows when TCGplayer has a price
for the card.

## Not used

- pokemontcg.io: deprecated, new registrations closed.
- Scrydex: paid; only relevant for pokemontcg.io migrations.

## Japanese card names — type-null/PTCG-database, TCGdex and PokeAPI (2026-12-23)

`Backend/catalog/japanese-names.csv` gives the printed Japanese name for each
English card name (3,783 names, 95% of Japanese cards). Its `source` column:

| Source | From | Licence |
|---|---|---|
| `official` | [type-null/PTCG-database](https://github.com/type-null/PTCG-database), a copy of the official pokemon-card.com card search | MIT for the compilation |
| `tcgdex` | [TCGdex](https://github.com/tcgdex/cards-database) cards linked to the same TCGplayer product | MIT |
| `species` | The Pokemon's official name from [PokeAPI](https://github.com/PokeAPI/pokeapi), with an ending or owner seen on other cards | BSD 3-Clause |
| `game` | The item's official name in the games, from PokeAPI, when pokemon-card.com lists a card with it | BSD 3-Clause |

Cards were paired by set code and number, or by TCGplayer product, and checked
against the Pokemon. Where the first two sources both have a card, they agree on
7,004 of 7,016 (the other 12 differ only in a subtitle). TCGdex names that
pokemon-card.com and PokeAPI don't back were dropped, because some of its vintage
Trainers are machine translated. Nothing here was translated by us. Keep the
licence notices with the data. To add a name, add it to the file and to
`public.japanese_names` in a new migration.
