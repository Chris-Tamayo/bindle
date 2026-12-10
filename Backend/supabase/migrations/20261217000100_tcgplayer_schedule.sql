-- Daily jobs after the switch to TCGplayer for Japanese cards and missing
-- English images (Docs/providers.md). Times are UTC, as before:
--   06:00 ingest-tcgdex-daily      TCGdex, English only (newest 3 sets)
--   06:15 ingest-tcgplayer-daily   Japanese catalog + prices (newest 5 groups),
--                                  then English images for the newest 10 groups
--   06:30 ingest-prices-daily      TCGdex prices, English only
--   06:45 ingest-tcgplayer-prices  Japanese prices for a rotating 10 older groups
-- tcgcsv refreshes at about 20:00 UTC, so 06:15 always sees the latest day.
-- Hosted only (pg_cron + pg_net + Vault), same secrets as before.
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron')
     or not exists (select 1 from pg_namespace where nspname = 'net') then
    raise notice 'pg_cron or pg_net not installed; TCGplayer schedule skipped';
    return;
  end if;

  perform cron.schedule('ingest-tcgdex-daily', '0 6 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgdex?lang=en&recent=3',
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 120000
    )
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);

  perform cron.schedule('ingest-prices-daily', '30 6 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgdex?prices=1&lang=en&' || slice,
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    from unnest(array['recent=3', 'rotate=3']) as slice
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);

  perform cron.schedule('ingest-tcgplayer-daily', '15 6 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgplayer?' || query,
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    from unnest(array['lang=ja&recent=5', 'lang=en&images=1&recent=10']) as query
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);

  perform cron.schedule('ingest-tcgplayer-prices', '45 6 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgplayer?lang=ja&rotate=10',
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);
end
$outer$;
