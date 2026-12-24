-- Usernames can be changed as often as you like (Chris, 2026-12-24). The wait
-- of 30 days between changes is gone; the format, blocked word and uniqueness
-- rules in username_problem stay. Everything links to an account by id, so
-- pages, likes and credits follow a new name at once.
create or replace function public.claim_username(desired text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  candidate text := lower(trim(desired));
  problem text;
  current_profile public.profiles;
begin
  if me is null then raise exception 'sign in required' using errcode = '42501'; end if;

  select * into current_profile from public.profiles where id = me for update;
  if not found then
    insert into public.profiles (id) values (me) returning * into current_profile;
  end if;

  if current_profile.username = candidate then return candidate; end if;

  problem := public.username_problem(candidate, me);
  if problem is not null then raise exception '%', problem using errcode = 'P0001'; end if;

  update public.profiles
     set username = candidate, username_changed_at = now(), updated_at = now()
   where id = me;
  return candidate;
exception when unique_violation then
  raise exception 'That username is taken.' using errcode = 'P0001';
end;
$$;
