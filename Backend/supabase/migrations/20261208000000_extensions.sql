-- Phase 0: extensions the card catalog and search will rely on (Phase 2).
-- pg_trgm: forgiving fuzzy matching on card / set / creator names.
-- unaccent: accent-insensitive search ("Flabébé" vs "Flabebe").
create schema if not exists extensions;
create extension if not exists pg_trgm with schema extensions;
create extension if not exists unaccent with schema extensions;

-- Immutable wrapper so normalized search text can be indexed.
create or replace function public.normalize_search_text(input text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select regexp_replace(
           lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(input, ''))),
           '[^[:alnum:][:space:]]+', '', 'g'
         )
$$;

comment on function public.normalize_search_text(text) is
  'Lowercase, strip accents and punctuation for card/set/creator search (PRD: Card picker).';
