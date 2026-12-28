# Bindle backend (Supabase)

Supabase was chosen in the PRD (Q6). This folder holds the Supabase project:
SQL migrations, edge functions, seed data and, from Phase 2, the TCGdex
ingestion job.

```text
supabase/
  config.toml        local CLI config (no secrets)
  migrations/        schema, applied in filename order
  functions/         edge functions (Deno)
  seed.sql           local-only seed data
```

## Local development

Requires the [Supabase CLI](https://supabase.com/docs/guides/cli) and Docker.

```sh
cd Backend
cp .env.example .env          # fill in as phases need it
supabase start                # Postgres, Auth, API, Studio on 5432x ports
supabase db reset             # re-apply migrations + seed
supabase functions serve health
curl http://127.0.0.1:54321/functions/v1/health
```

`supabase start` prints the local API URL and anon key. Put them in
`Config/Secrets.xcconfig` so the simulator app talks to your local stack.

## Card catalog (Phase 2)

Cards and sets come from TCGdex through the `ingest-tcgdex` edge function,
which calls the `ingest_tcgdex_set` database function once per set. The app
reads the catalog through `search_cards` and `list_card_sets`; it never calls
TCGdex directly.

Bindle catalogs physical cards only. TCGdex also lists the Pokémon TCG Pocket
phone game (series `tcgp`, English set ids `A1` … `B2a`, `P-A`), so the job
drops those sets from the set list, and `ingest_tcgdex_set` refuses any set in
that series (`is_digital_only_set`).

The function only accepts callers that send its `INGEST_TOKEN` secret as a
bearer token. It writes to the database with the project's own secret key,
which Supabase provides to edge functions automatically. Generate the token on
your machine; it never needs to leave it or go into git.

First load (all English and Japanese sets, in batches):

```sh
cd Backend
supabase link --project-ref <ref>
supabase db push
export INGEST_TOKEN=$(openssl rand -hex 32)
supabase secrets set INGEST_TOKEN="$INGEST_TOKEN"
supabase functions deploy ingest-tcgdex
supabase functions deploy health
SUPABASE_URL=https://<ref>.supabase.co scripts/ingest-all.sh
```

Japanese cards, and images for English cards TCGdex has none for, come from
TCGplayer through tcgcsv.com (`ingest-tcgplayer`, see Docs/providers.md):

```sh
supabase functions deploy ingest-tcgplayer
SUPABASE_URL=https://<ref>.supabase.co scripts/ingest-tcgplayer.sh ja        # Japanese catalog + prices
SUPABASE_URL=https://<ref>.supabase.co scripts/ingest-tcgplayer.sh images    # fill missing English images, map TCGplayer ids
# Price history from the tcgcsv archive (1st of each month since 2024-02-08), after the images pass:
SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_KEY=... scripts/backfill-price-history.py
```

Daily refresh of the newest sets: the `daily_ingest_schedule` migration sets
up a `pg_cron` job (06:00 UTC) that calls the function for `en`;
`tcgplayer_schedule` adds the Japanese catalog and English image jobs. It
reads the project URL and token from Vault, so create those once per hosted
project in the SQL editor (nothing secret goes in git):

```sql
select vault.create_secret('https://<ref>.supabase.co', 'project_url');
select vault.create_secret('<INGEST_TOKEN value>', 'ingest_token');
```

Price history lives in `price_history`: one row per card, printing and day,
written only when a price moves. `prune_price_history(7)` (cron 14:30 UTC, after the English price slots end at 13:59)
keeps the last 7 days daily and one row a month before that, so the free
plan's 500 MB holds years of it. On Pro, keep everything daily with
`select cron.schedule('prune-price-history', '30 14 * * *', 'select public.prune_price_history(3650)');`
and re-run the backfill with `--every 7` or `--every 1`.

Check runs with `select * from ingestion_runs order by created_at desc limit 20;`.
A set that needed a second try is logged with `status = 'retried'`, one that
failed twice with `status = 'error'` and the error text.

### Keeping the catalog complete

The `catalog_completeness` migration (audit of 2026-12-10) guards against
cards, pictures and links going missing:

- **Every set comes round again.** Besides the newest sets, a nightly rotation
  re-reads older ones: 9 TCGdex sets (05:00-05:20 UTC, three calls), 20
  Japanese TCGplayer groups (05:30-05:40) and 10 English picture groups
  (05:50), so each set is refreshed every 3-4 weeks. A set that fails is
  retried once, then logged.
- **Set series** checked against a source are kept in
  [catalog/verified-sets.csv](catalog/README.md) and win over the import.
- **Cards printed without a number** (vintage Japanese sets, My First Battle)
  are kept, ordered Pokémon by name, then Trainers, then Energy. Promos
  printed only with a code ("M-P") are numbered "M-P 1", "M-P 2"... in
  TCGplayer product order, which never changes for a card.
- **Pictures** come from the exact TCGplayer product TCGdex links a card to
  before any name + number guessing; a printing without a picture shows its
  plain twin's (`cards.borrowed_from_card_id`). `cards.image_source` says
  where each picture comes from.
- **English cards TCGdex doesn't list** (Jumbo cards, My First Battle, the
  Lycanroc trainer kit, e-Reader sample, Trading Card Game Classic) come from their TCGplayer groups:
  `ENGLISH_EXTRA_GROUPS` in `functions/_shared/tcgplayer.ts`, run by
  `ingest-tcgplayer?lang=en&extras=1` nightly, prices included.
- **Promos no source lists** were added once from CardCorpus (migration
  `20261231002900`, ids `cardcorpus-…`). No import touches them and they
  don't count in `set_coverage`.
- **Reprint sets no import has** (World Championship decks, Prize Packs, Trick
  or Trade and more, migration `20261231003100`) work the same way. Their
  prices come nightly from `LINKED_PRICE_GROUPS`
  (`ingest-tcgplayer?lang=en&linked=1`), matched by `provider_ids.tcgplayer`.
- **Duplicate listings.** When TCGplayer lists one card twice in a group, the
  later product is kept but hidden (`cards.duplicate_of`), so search and set
  lists show it once and nothing that names either id breaks.
- **Re-running groups.** The backfill script reports a failed call and carries
  on; re-run just the groups that failed with
  `scripts/ingest-tcgplayer.sh images 24837,1938` (TCGplayer group ids).
- **Links no rule can make** live in `card_link_overrides` (set, number,
  TCGplayer product id), checked by hand.
- **Coverage.** `set_coverage` holds, per set, our cards against what the
  source listed and counted, and cards without a picture or a link. The
  `health` function returns `catalog_health()` and says `degraded` when a set
  has fewer cards than its source lists, an ingest failed twice in the last
  day, or a set hasn't been re-read in 35 days. The sets with gaps are in
  `worst_sets`:

```sh
curl -s https://<ref>.supabase.co/functions/v1/health | python3 -m json.tool
```

### Set pictures

Set lists show each set's official picture (owner, 2026-12-15), copied into
the public `set-images` storage bucket so the app never loads from the
official sites directly:

- **English:** the logo from pokemon.com's
  [expansions page](https://www.pokemon.com/us/pokemon-tcg/trading-card-expansions),
  EX Ruby & Sapphire (2003) onwards. Matched to TCGdex sets by name; Trainer
  Galleries, Shiny Vaults and the like show their main set's logo.
  pokemon.com's bot protection refuses its set-list feed to servers (the
  pictures load fine), so the function falls back to the list in
  `functions/_shared/english-expansions.ts`: add a row there when pokemon.com
  lists a new set.
- **Japanese:** the booster pack from pokemon-card.com's
  [product search](https://www.pokemon-card.com/products/index.html?productType=expansion)
  (every expansion back to 1996), cropped to the pack. Matched to TCGplayer
  groups by the set code in the picture's file name, else by being the only
  pack released that week; same-day twins whose files carry no code are
  listed by hand in `JAPANESE_OVERRIDES` (`functions/_shared/official-sets.ts`).

Anything neither site lists (Base Set to Skyridge, promos, decks, boxes) keeps
the TCGdex logo, else its cover card. The `sync-set-images` function copies
up to 8 English or 2 Japanese new or changed pictures per call; a weekly cron (Monday 07:10 UTC)
picks up new sets. First fill, or to see the matches:

```sh
supabase functions deploy sync-set-images
SUPABASE_URL=https://<ref>.supabase.co scripts/sync-set-images.sh          # en and ja
SUPABASE_URL=https://<ref>.supabase.co scripts/sync-set-images.sh ja dry   # matches only
```

## Tests

SQL tests run on plain PostgreSQL 17 with pg_cron, as on RDS.
`Backend/postgres/platform.sql` stands in for what Supabase provides (see
below). CI runs them on every backend change:

```sh
for f in Backend/postgres/platform.sql Backend/supabase/migrations/*.sql \
         Backend/supabase/seed.sql Backend/tests/[1-9]*.sql; do psql -v ON_ERROR_STOP=1 -f "$f"; done
node --experimental-strip-types --test Backend/tests/*.test.ts
```

## Plain PostgreSQL (AWS)

The same migrations run on RDS PostgreSQL 17 behind PostgREST, with Cognito
sign-in. Before the first migration, apply `Backend/postgres/platform.sql`
once, as the user that runs the migrations. It provides:

- Roles `anon`, `authenticated`, `service_role`, and `authenticator`, the
  login role PostgREST connects as (give it `LOGIN` and a password).
- `auth.uid()`, the `sub` claim of the token PostgREST verified. The Cognito
  sub is the user id; there is no mapping table.
- `auth.users`, one row per person who has signed in, and
  `auth.ensure_user()`, PostgREST's pre-request hook, which adds that row (and
  so the profile) on the first write request after sign-in.

PostgREST settings this relies on: `db-anon-role = "anon"`,
`db-pre-request = "auth.ensure_user"`, `db-schemas = "public"`, and a token
whose role claim is `authenticated` for signed-in users (`jwt-role-claim-key`).

Scheduled jobs: the SQL-only ones (telemetry purge, set covers, price history
pruning) stay in pg_cron, which needs `shared_preload_libraries = pg_cron` and
`cron.database_name` set to the app database in the RDS parameter group. The
jobs that called edge functions over pg_net with Vault secrets aren't created
on RDS; EventBridge Scheduler calls the Lambdas instead.

## Environments

Three hosted Supabase projects, one per environment: `bindle-dev`,
`bindle-staging`, `bindle-prod`. Link one and push migrations with:

```sh
supabase link --project-ref <ref>
supabase db push
supabase functions deploy health
supabase secrets set --env-file .env
```

Never commit service-role keys, Apple secrets or affiliate IDs. The iOS app
only ever gets the project URL and anon key; row-level security does the rest.
