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

First load (all English and Japanese sets, in batches):

```sh
supabase functions deploy ingest-tcgdex
SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=<service role key> \
  Backend/scripts/ingest-all.sh
```

Daily refresh of the newest sets: schedule with `pg_cron` + `pg_net` in the
SQL editor of each hosted project (the key is stored in Vault, not in git):

```sql
select vault.create_secret('<service role key>', 'service_role_key');
select cron.schedule('ingest-tcgdex-daily', '0 6 * * *', $$
  select net.http_post(
    url := 'https://<ref>.supabase.co/functions/v1/ingest-tcgdex?lang=' || lang || '&recent=10',
    headers := jsonb_build_object('Authorization', 'Bearer ' ||
      (select decrypted_secret from vault.decrypted_secrets where name = 'service_role_key'))
  ) from unnest(array['en', 'ja']) as lang;
$$);
```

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
