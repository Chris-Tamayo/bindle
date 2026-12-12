-- Faster card search.
--
-- search_cards used to test every card in the catalog on each keystroke: a
-- regex per search term over name + set name + number, plus two trigram
-- similarity calls written as functions, which no index can serve. That is a
-- full scan of the catalog per search and the cause of the occasional
-- statement timeout (HTTP 500, Postgres 57014).
--
-- Same results, now index-backed:
--   * cards.search_text holds "name set-name number" (normalized), kept up to
--     date by triggers, with a trigram GIN index. Each term must appear in it
--     (LIKE '%term%', indexable) before the exact word-prefix regex runs.
--   * The fuzzy branches use the % and <% operators, which the existing
--     trigram index on normalized_name serves, with the thresholds the old
--     function calls used.

alter table public.cards add column if not exists search_text text;

create or replace function public.card_search_text(card_name text, set_name text, card_number text)
returns text
language sql
immutable
set search_path = ''
as $$
  select public.normalize_search_text(card_name) || ' ' || coalesce(public.normalize_search_text(set_name), '') || ' ' || lower(card_number)
$$;

update public.cards c
set search_text = public.card_search_text(c.name, s.name, c.number)
from public.card_sets s
where s.id = c.set_id
  and c.search_text is distinct from public.card_search_text(c.name, s.name, c.number);

create index if not exists cards_search_text_trgm on public.cards using gin (search_text extensions.gin_trgm_ops);

-- Keep search_text current when a card is added or renamed or moves set...
create or replace function public.cards_set_search_text()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.search_text := public.card_search_text(
    new.name, (select s.name from public.card_sets s where s.id = new.set_id), new.number
  );
  return new;
end
$$;

drop trigger if exists cards_search_text on public.cards;
create trigger cards_search_text
  before insert or update of name, number, set_id on public.cards
  for each row execute function public.cards_set_search_text();

-- ...and when a set is renamed.
create or replace function public.card_sets_refresh_search_text()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  update public.cards c
  set search_text = public.card_search_text(c.name, new.name, c.number)
  where c.set_id = new.id;
  return null;
end
$$;

drop trigger if exists card_sets_search_text on public.card_sets;
create trigger card_sets_search_text
  after update of name on public.card_sets
  for each row when (old.name is distinct from new.name)
  execute function public.card_sets_refresh_search_text();

create or replace function public.search_cards(
  query text default '',
  lang text default null,
  set_filter uuid default null,
  page_size integer default 30,
  page_offset integer default 0
)
returns table (
  id uuid,
  tcgdex_id text,
  name text,
  number text,
  language text,
  rarity text,
  image_base text,
  set_id uuid,
  set_name text,
  release_date date,
  score real
)
language sql
stable
security invoker
set search_path = ''
-- Thresholds for the % and <% operators, matching the explicit checks below
-- so the trigram index finds every row those checks accept.
set pg_trgm.similarity_threshold = 0.3
set pg_trgm.word_similarity_threshold = 0.45
as $$
  with q as (
    select public.normalize_search_text(query) as nq,
           array_remove(regexp_split_to_array(public.normalize_search_text(query), ' '), '') as terms
  ), candidates as (
    -- Every term appears somewhere in the card's text (index), then as the
    -- start of a word (exact check).
    select c.id
    from public.cards c, q
    where q.nq <> ''
      -- The first four terms narrow through the index (a missing term is a
      -- match-all pattern the index skips); the regex below checks them all.
      and c.search_text like '%' || coalesce(q.terms[1], '') || '%'
      and c.search_text like '%' || coalesce(q.terms[2], '') || '%'
      and c.search_text like '%' || coalesce(q.terms[3], '') || '%'
      and c.search_text like '%' || coalesce(q.terms[4], '') || '%'
      and not exists (
        select 1 from unnest(q.terms) as t
        where c.search_text !~ ('(^| )' || t)
      )
    union
    select c.id
    from public.cards c, q
    where q.nq <> ''
      and c.normalized_name operator(extensions.%) q.nq
      and extensions.similarity(c.normalized_name, q.nq) > 0.3
    union
    select c.id
    from public.cards c, q
    where q.nq <> ''
      and q.nq operator(extensions.<%) c.normalized_name
      and extensions.word_similarity(q.nq, c.normalized_name) > 0.45
  ), matched as (
    select c.*, s.name as set_name, s.release_date,
           case
             when q.nq = '' then 0
             when c.normalized_name = q.nq then 3
             when c.normalized_name like q.nq || '%' then 2
             else greatest(extensions.similarity(c.normalized_name, q.nq), extensions.word_similarity(q.nq, c.normalized_name))
           end::real as score
    from public.cards c
    join public.card_sets s on s.id = c.set_id
    cross join q
    where c.duplicate_of is null
      and (lang is null or c.language = lang)
      and (set_filter is null or c.set_id = set_filter)
      and (q.nq = '' or c.id in (select candidates.id from candidates))
  )
  select m.id, m.tcgdex_id, m.name, m.number, m.language, m.rarity, m.image_base,
         m.set_id, m.set_name, m.release_date, m.score
  from matched m
  order by m.score desc, m.release_date desc nulls last, m.sort_number nulls last, m.number
  limit least(greatest(page_size, 1), 100)
  offset greatest(page_offset, 0)
$$;
grant execute on function public.search_cards(text, text, uuid, integer, integer) to anon, authenticated;
