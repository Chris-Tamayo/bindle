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
| SLA | None (community maintained). Ingest daily into our DB; the app never calls TCGdex at request time. |
| Rate limits | **verify** before the ingestion job ships (Phase 2) |
| Image-use terms | **verify** in Phase 0 / before Phase 2 and record here |

## Prices — TCGdex embedded snapshot (MVP)

TCGplayer USD and Cardmarket EUR values inside TCGdex card responses.
USD by default, EUR only as a labeled fallback, never mixed in one total.
Paid aggregator (JustTCG, Pokemon Price Tracker) only if history,
per-condition or graded prices are needed later.

## Affiliate (Phase 6, apply before launch)

| Program | Status | Rate | Window | Payout | Disclosure |
|---|---|---|---|---|---|
| TCGplayer via Impact | **not applied** | **verify in Impact** | 48h first click (per PRD) | 45 days after month end | "Affiliate link — price to you does not change" |
| eBay Partner Network | **not applied** | 3% collectibles (per PRD, verify) | 24h Buy It Now | Monthly, $10 min | same |

Partner IDs live only in backend secrets (`Backend/.env.example`).

## Not used

- pokemontcg.io: deprecated, new registrations closed.
- Scrydex: paid; only relevant for pokemontcg.io migrations.
