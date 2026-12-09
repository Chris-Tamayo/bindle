-- Daily price refresh (PRD: Prices are cached server-side and refreshed on a
-- schedule). Each language gets the newest 3 sets every day plus a rotating
-- slice of 3 older sets, so every set is refreshed every few weeks without
-- hammering TCGdex. Same Vault secrets as the catalog job; hosted only.
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron')
     or not exists (select 1 from pg_namespace where nspname = 'net') then
    raise notice 'pg_cron or pg_net not installed; daily price schedule skipped';
    return;
  end if;

  perform cron.schedule('ingest-prices-daily', '30 6 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgdex?prices=1&lang=' || lang || '&' || slice,
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    from unnest(array['en', 'ja']) as lang, unnest(array['recent=3', 'rotate=3']) as slice
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);
end
$outer$;
