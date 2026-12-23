-- Usernames follow Instagram's rules (Chris, 2026-12-23): up to 30 letters,
-- numbers, periods and underscores, no period first or last and no two in a
-- row. Ours also keep the 3 character minimum. claim_username still lowercases
-- first, so case never matters. Every username allowed before still is.
-- The app checks the same rules in Core/Auth/UsernameRules.swift.
alter table public.profiles
  drop constraint username_format,
  add constraint username_format check (
    username is null
    or (char_length(username) between 3 and 30 and username ~ '^[a-z0-9_]+(\.[a-z0-9_]+)*$')
  );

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
    when exists (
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
