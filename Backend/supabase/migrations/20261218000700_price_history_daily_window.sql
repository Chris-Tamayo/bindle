-- Most market prices move a little every day, so "only when it moved" still
-- writes ~61k rows (~9.5 MB) a night. Fourteen daily days would level off near
-- 130 MB on the free plan; seven keeps it near 65 MB. Older days still keep the
-- last row of each month. On Pro, raise this (e.g. 3650) for daily history.
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron') then
    raise notice 'pg_cron not installed; price history pruning not rescheduled';
    return;
  end if;
  perform cron.schedule('prune-price-history', '30 14 * * *', $job$ select public.prune_price_history(7) $job$);
end
$outer$;
