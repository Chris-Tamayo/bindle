-- Daily TCGdex refresh of the newest sets (PRD: Card data).
-- Hosted projects only: needs pg_cron and pg_net, so it is skipped where they
-- aren't available (plain Postgres in CI). The job reads the project URL and
-- the ingest token from Vault, so nothing secret is in git; until both
-- secrets exist the job does nothing. Create them once per project:
--   select vault.create_secret('https://<ref>.supabase.co', 'project_url');
--   select vault.create_secret('<INGEST_TOKEN value>', 'ingest_token');
do $outer$
begin
  if not exists (select 1 from pg_available_extensions where name = 'pg_cron')
     or not exists (select 1 from pg_available_extensions where name = 'pg_net')
     or not exists (select 1 from pg_namespace where nspname = 'vault') then
    raise notice 'pg_cron, pg_net or Vault not available; daily ingest schedule skipped';
    return;
  end if;

  create extension if not exists pg_cron;
  create extension if not exists pg_net;

  perform cron.schedule('ingest-tcgdex-daily', '0 6 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgdex?lang=' || lang || '&recent=3',
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 120000
    )
    from unnest(array['en', 'ja']) as lang
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);
end
$outer$;
