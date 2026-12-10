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

## Tests

SQL tests run on plain Postgres with `Backend/tests/00_supabase_stub.sql`
standing in for Supabase's roles. CI runs them on every backend change:

```sh
for f in Backend/tests/00_supabase_stub.sql Backend/supabase/migrations/*.sql \
         Backend/supabase/seed.sql Backend/tests/[1-9]*.sql; do psql -v ON_ERROR_STOP=1 -f "$f"; done
node --experimental-strip-types --test Backend/tests/*.test.ts
```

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
