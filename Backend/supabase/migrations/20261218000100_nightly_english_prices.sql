-- Every English set's prices, every night (owner, 2026-12-10: "need to
-- refresh every set nightly"). TCGdex embeds prices only in single-card
-- responses, so one call can't cover a night: the job now runs every 5
-- minutes from 07:00 to 13:55 UTC, and each run refreshes the next 3 sets
-- (slot 0 = sets 1-3, slot 1 = sets 4-6, ...). 84 runs cover 252 sets; runs
-- past the last set do nothing. Each run finishes inside its 150 s timeout,
-- so runs never overlap, and TCGdex sees at most 6 requests at a time.
-- Every run also stores dated price snapshots, so price history builds up daily.
-- Replaces the 'ingest-prices-daily' entry (newest 3 + rotating 3) in place;
-- the Japanese TCGplayer price jobs are separate. Hosted only.
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron')
     or not exists (select 1 from pg_namespace where nspname = 'net') then
    raise notice 'pg_cron or pg_net not installed; nightly price schedule skipped';
    return;
  end if;

  perform cron.schedule('ingest-prices-daily', '*/5 7-13 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgdex?prices=1&lang=en&limit=3&slot='
             || (((extract(hour from now() at time zone 'utc')::int - 7) * 60
                  + extract(minute from now() at time zone 'utc')::int) / 5)::text,
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);
end
$outer$;
