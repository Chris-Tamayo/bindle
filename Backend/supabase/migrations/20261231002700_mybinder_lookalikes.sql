-- Nobody can take a username that looks like @mybinder (Chris, 2026-12-28:
-- starter pages now show "@mybinder" as their creator, so the name has to be
-- trustworthy). Names containing "mybinder" were already refused; this adds
-- the ones that only look like it: rnybinder, myb1nder, mybinderr, mybindr.
--
-- Functions only: no table or row changes. Accounts that already have a name
-- keep it. To undo: re-run username_problem from
-- 20261231000800_usernames_with_periods.sql, then
-- drop function public.looks_like_mybinder(text);

create function public.looks_like_mybinder(candidate text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  -- Without separators, look-alike letters read as the letter they imitate
  -- (rn as m, cl as d, 1 and l as i, 3 as e, 8 as b, v as y) and repeated
  -- letters count once.
  select folded ~ 'mybind[ea]?r'
    -- "mi" only at the start: "kamibinder" is someone's own name.
    or folded ~ '^mibind[ea]?r'
  from (
    select regexp_replace(
      translate(replace(replace(translate(lower(candidate), '_.', ''), 'rn', 'm'), 'cl', 'd'), '1l38v', 'iieby'),
      '(.)\1+', '\1', 'g') as folded
  ) f
$$;
revoke all on function public.looks_like_mybinder(text) from public, anon, authenticated;

create or replace function public.username_problem(candidate text, for_user uuid default null)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when candidate is null or candidate !~ '^[a-z0-9_.]{3,30}$'
      then 'Use 3-30 letters, numbers, periods or underscores.'
    when candidate !~ '^[a-z0-9_]+(\.[a-z0-9_]+)*$'
      then 'A username can''t start or end with a period, or have two in a row.'
    -- Periods, like underscores, can't be used to hide a blocked word.
    when public.looks_like_mybinder(candidate) or exists (
      select 1 from public.blocked_username_terms t
      where translate(candidate, '_.', '') like '%' || t.term || '%'
    ) then 'That username isn''t allowed.'
    when exists (
      select 1 from public.profiles p
      where p.username = candidate and p.id is distinct from for_user
    ) then 'That username is taken.'
    else null
  end
$$;
