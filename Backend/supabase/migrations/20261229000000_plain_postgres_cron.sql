-- AWS move, phase B: SQL-only scheduled jobs on plain PostgreSQL (RDS).
--
-- On Supabase pg_cron came preinstalled, so the earlier migrations scheduled
-- these three jobs. RDS has pg_cron but doesn't install it, so those
-- migrations skipped them there. This installs pg_cron where it is loaded
-- (RDS parameter group: shared_preload_libraries = pg_cron and
-- cron.database_name = this database) and schedules the
-- same jobs with the same times. On Supabase it reschedules them unchanged.
--
-- The jobs that called edge functions over HTTP (pg_net, with the URL and
-- token in Vault) are not here: they move to EventBridge Scheduler calling the
-- Lambdas. The earlier migrations skip them wherever pg_net is missing, and
-- RDS has no pg_net, so they never exist there.
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron') then
    if not exists (select 1 from pg_available_extensions where name = 'pg_cron')
       or current_setting('shared_preload_libraries') !~ 'pg_cron'
       or current_setting('cron.database_name', true) is distinct from current_database() then
      raise notice 'pg_cron not loaded for this database; SQL schedules skipped';
      return;
    end if;
    create extension pg_cron;
  end if;

  perform cron.schedule('purge-old-telemetry', '15 7 * * *', 'select public.purge_old_telemetry()');
  perform cron.schedule('refresh-set-covers', '30 14 * * *', 'select public.refresh_set_covers()');
  perform cron.schedule('prune-price-history', '30 14 * * *', $job$ select public.prune_price_history(7) $job$);
end
$outer$;
