-- Card search: rank cards that match every word first, and skip the fuzzy
-- (typo) pass when those already fill the page.
--
-- Before, a card matching every word, through its name, set or number,
-- scored only by how similar its name was to the whole query. So
-- "pikachu base" put Pikachu from any set above Base Set Pikachu. Now:
--   3        exact name
--   2        name starts with the query
--   1 to 2   every word starts a word of the name, set or number
--            (1 + name similarity, so "pikachu base" puts Base Set Pikachu first)
--   0 to 1   typo matches (trigram similarity), as before
--
-- Speed: the word matches come from the search_text trigram index. The
-- fuzzy pass, which made common names like "pikachu" slow by also scoring
-- every name that looked a little like the query, now runs only when the
-- word matches don't fill the requested page. Fuzzy matches always ranked
-- below word matches, so the first pages are unchanged where the word
-- matches fill them.

-- Load pg_trgm before the function's SET clauses name its settings: until
-- the library is loaded they're unknown placeholders, which the migration
-- role isn't allowed to set ("permission denied to set parameter").
select extensions.similarity('', '');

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
set pg_trgm.similarity_threshold = 0.3
set pg_trgm.word_similarity_threshold = 0.45
as $$
  with q as (
    select public.normalize_search_text(query) as nq,
           array_remove(regexp_split_to_array(public.normalize_search_text(query), ' '), '') as terms,
           least(greatest(page_size, 1), 100) + greatest(page_offset, 0) as wanted
  ), browse as (
    -- Nothing typed: a whole set, or everything, in set order.
    select e.id, 0::real as score from public.cards e, q
    where e.duplicate_of is null
      and (lang is null or e.language = lang)
      and (set_filter is null or e.set_id = set_filter)
      and q.nq = ''
  ), words as (
    -- Every word starts a word of the card's name, set or number. The first
    -- four words narrow through the index; the regex checks all of them.
    select e.id,
           (case
              when e.normalized_name = q.nq then 3
              when e.normalized_name like q.nq || '%' then 2
              else 1 + extensions.similarity(e.normalized_name, q.nq)
            end)::real as score
    from public.cards e, q
    where e.duplicate_of is null
      and (lang is null or e.language = lang)
      and (set_filter is null or e.set_id = set_filter)
      and q.nq <> ''
      and e.search_text like '%' || coalesce(q.terms[1], '') || '%'
      and e.search_text like '%' || coalesce(q.terms[2], '') || '%'
      and e.search_text like '%' || coalesce(q.terms[3], '') || '%'
      and e.search_text like '%' || coalesce(q.terms[4], '') || '%'
      and not exists (select 1 from unnest(q.terms) as t where e.search_text !~ ('(^| )' || t))
  ), fuzzy as (
    -- Typos and near misses, only when the word matches don't fill the page.
    select e.id,
           greatest(extensions.similarity(e.normalized_name, q.nq), extensions.word_similarity(q.nq, e.normalized_name))::real as score
    from public.cards e, q
    where e.duplicate_of is null
      and (lang is null or e.language = lang)
      and (set_filter is null or e.set_id = set_filter)
      and q.nq <> ''
      and (select count(*) from words) < q.wanted
      and (
        (e.normalized_name operator(extensions.%) q.nq and extensions.similarity(e.normalized_name, q.nq) > 0.3)
        or (q.nq operator(extensions.<%) e.normalized_name and extensions.word_similarity(q.nq, e.normalized_name) > 0.45)
      )
      and not exists (select 1 from words w where w.id = e.id)
  ), hits as (
    select * from browse
    union all select * from words
    union all select * from fuzzy
  )
  select c.id, c.tcgdex_id, c.name, c.number, c.language, c.rarity, c.image_base,
         c.set_id, s.name, s.release_date, h.score
  from hits h
  join public.cards c on c.id = h.id
  join public.card_sets s on s.id = c.set_id
  order by h.score desc, s.release_date desc nulls last, c.sort_number nulls last, c.number
  limit least(greatest(page_size, 1), 100)
  offset greatest(page_offset, 0)
$$;
grant execute on function public.search_cards(text, text, uuid, integer, integer) to anon, authenticated;
