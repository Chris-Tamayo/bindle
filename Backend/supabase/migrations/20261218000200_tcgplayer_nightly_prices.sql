-- Every Japanese set's prices refresh nightly (Chris, 2026-12-10), replacing
-- the rotating 10 groups a day. ingest-tcgplayer?prices=1 fetches only each
-- group's /prices from tcgcsv (one request per group, 250 ms apart).
-- 24 slots, every 5 minutes from 07:00 to 08:55 UTC, 25 groups each: room for
-- 600 groups (Pokemon Japan had 464 on 2026-12-10). Slot n covers groups
-- [25n, 25n + 25) of the list sorted oldest first. tcgcsv updates at ~20:00
-- UTC, so every slot sees the same day's data. Hosted only.
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron')
     or not exists (select 1 from pg_namespace where nspname = 'net') then
    raise notice 'pg_cron or pg_net not installed; nightly TCGplayer prices skipped';
    return;
  end if;

  perform cron.schedule('ingest-tcgplayer-prices', '*/5 7-8 * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/ingest-tcgplayer?lang=ja&prices=1&limit=25&offset='
             || (((extract(hour from now() at time zone 'utc')::int - 7) * 12
                 + extract(minute from now() at time zone 'utc')::int / 5) * 25)::text,
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);
end
$outer$;
