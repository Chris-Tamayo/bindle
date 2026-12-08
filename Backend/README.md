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
