-- Set pictures from the official sites (owner, 2026-12-15: "for set images, can
-- you use images here: https://www.pokemon.com/us/pokemon-tcg/trading-card-expansions
-- instead? and find similar reliable source for japanese").
--
-- official_image_url: our own copy of the set's picture, in the public
--   set-images bucket: the pokemon.com logo for English sets, the
--   pokemon-card.com booster pack (trimmed to the pack) for Japanese ones.
--   Copied, not hotlinked, so the app never depends on those sites being up
--   or keeping their file names.
-- official_image_source: the picture's address on the official site, so the
--   weekly sync only downloads a picture again when the site changes it.
-- Sets neither site lists (English before 2003, promos, decks) keep logo_url
-- and cover_image; the app falls back to those. Filled by sync-set-images.
alter table public.card_sets
  add column official_image_url text,
  add column official_image_source text;

-- Payload: { language, set, url, source }. Only our bucket and the two official sites are accepted.
create or replace function public.ingest_official_set_image(payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  url text := nullif(payload->>'url', '');
  source text := nullif(payload->>'source', '');
  updated integer;
begin
  if url is null or url !~ '^https://[A-Za-z0-9.-]+(:[0-9]+)?/storage/v1/object/public/set-images/[A-Za-z0-9._/-]+$' then
    return 0;
  end if;
  if source is null or source !~ '^https://www\.(pokemon\.com|pokemon-card\.com)/' then
    return 0;
  end if;
  update public.card_sets s
  set official_image_url = url, official_image_source = source, updated_at = now()
  where s.language = payload->>'language' and s.tcgdex_id = payload->>'set'
    and (s.official_image_url is distinct from url or s.official_image_source is distinct from source);
  get diagnostics updated = row_count;
  return updated;
end;
$$;
revoke all on function public.ingest_official_set_image(jsonb) from public, anon, authenticated;
grant execute on function public.ingest_official_set_image(jsonb) to service_role;

drop function if exists public.list_card_sets(text);
create function public.list_card_sets(lang text default null)
returns table (
  id uuid, tcgdex_id text, name text, language text, release_date date, total_cards integer,
  logo_url text, symbol_url text, cover_image text, official_image_url text
)
language sql
stable
security invoker
set search_path = ''
as $$
  select s.id, s.tcgdex_id, s.name, s.language, s.release_date, s.total_cards, s.logo_url, s.symbol_url, s.cover_image,
    s.official_image_url
  from public.card_sets s
  where lang is null or s.language = lang
  order by s.release_date desc nulls last, s.name
$$;
grant execute on function public.list_card_sets(text) to anon, authenticated;

-- Public bucket for the copies: anyone can read, only the service role writes.
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'storage') then
    raise notice 'storage schema not installed; set-images bucket skipped';
    return;
  end if;
  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('set-images', 'set-images', true, 2097152, array['image/png', 'image/jpeg'])
  on conflict (id) do update set public = true;
end
$outer$;

-- Weekly, Monday 07:10 UTC: new sets appear on the official sites about once a
-- month, and a set already copied costs one feed read and no download.
do $outer$
begin
  if not exists (select 1 from pg_namespace where nspname = 'cron')
     or not exists (select 1 from pg_namespace where nspname = 'net') then
    raise notice 'pg_cron or pg_net not installed; set image schedule skipped';
    return;
  end if;
  perform cron.schedule('sync-set-images', '10 7 * * 1', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
             || '/functions/v1/sync-set-images?lang=' || lang,
      headers := jsonb_build_object('Authorization', 'Bearer ' ||
        (select decrypted_secret from vault.decrypted_secrets where name = 'ingest_token')),
      timeout_milliseconds := 150000
    )
    from unnest(array['en', 'ja']) as lang
    where exists (select 1 from vault.decrypted_secrets where name = 'ingest_token')
      and exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $job$);
end
$outer$;
