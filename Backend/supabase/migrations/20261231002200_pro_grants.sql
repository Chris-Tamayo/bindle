-- Free MyBinder Pro for people Chris chooses, for good or until a date
-- (Docs/decisions.md, 2026-12-23). Granted only with
-- Backend/scripts/pro-access.py, which runs these functions as the database
-- admin. They live in their own schema, which the API doesn't serve and none of
-- its roles can use (platform.sql gives service_role everything in public).
create schema staff;
revoke all on schema staff from public;

alter table public.profiles add column pro_until timestamptz;
comment on column public.profiles.pro_until is
  'When granted Pro (is_pro) ends. Null with is_pro: no end date. Set by grant_pro and end_pro only.';

-- Who got Pro and why: one row per change. Nobody can read it through the
-- API, not even the person it is about.
create table staff.pro_grants (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  action text not null check (action in ('grant', 'end')),
  pro_until timestamptz,
  note text not null check (char_length(btrim(note)) between 1 and 500),
  created_at timestamptz not null default now()
);
create index pro_grants_user on staff.pro_grants (user_id, created_at desc);
alter table staff.pro_grants enable row level security;
revoke all on staff.pro_grants from public;

-- The one account with this username (with or without @) or email.
create function staff.pro_account(who text) returns uuid
language plpgsql stable
set search_path = ''
as $$
declare
  wanted text := lower(btrim(who));
  found uuid[];
begin
  if ltrim(wanted, '@') like '%@%' then
    select array_agg(p.id) into found
    from auth.users u join public.profiles p on p.id = u.id where lower(u.email) = wanted;
  else
    select array_agg(p.id) into found from public.profiles p where p.username = ltrim(wanted, '@');
  end if;
  if found is null then
    raise exception 'No account matches %. They need to sign in to MyBinder once first.', who using errcode = 'P0001';
  elsif cardinality(found) > 1 then
    raise exception 'More than one account uses %. Use the username instead.', who using errcode = 'P0001';
  end if;
  return found[1];
end;
$$;

-- Gives Pro, or changes when it ends. Null ends_at: no end date.
create function staff.grant_pro(who text, ends_at timestamptz, note text) returns void
language plpgsql
set search_path = ''
as $$
declare
  account uuid := staff.pro_account(who);
begin
  if ends_at <= now() then
    raise exception 'The end date has to be in the future.' using errcode = 'P0001';
  end if;
  update public.profiles set is_pro = true, pro_until = ends_at, updated_at = now() where id = account;
  insert into staff.pro_grants (user_id, action, pro_until, note) values (account, 'grant', ends_at, note);
end;
$$;

-- Ends granted Pro now. A subscription bought from Apple isn't affected.
create function staff.end_pro(who text, note text) returns void
language plpgsql
set search_path = ''
as $$
declare
  account uuid := staff.pro_account(who);
begin
  update public.profiles set is_pro = false, pro_until = null, updated_at = now() where id = account;
  insert into staff.pro_grants (user_id, action, note) values (account, 'end', note);
end;
$$;

revoke all on function staff.pro_account(text) from public;
revoke all on function staff.grant_pro(text, timestamptz, text) from public;
revoke all on function staff.end_pro(text, text) from public;

-- is_pro comes back false once the end date has passed. Volatile, because the
-- first call after signing in makes the profile (20261230000000).
create or replace function public.my_profile()
returns public.profiles
language sql
volatile
security definer
set search_path = ''
as $$
  select (jsonb_populate_record(p, jsonb_build_object(
    'is_pro', p.is_pro and (p.pro_until is null or p.pro_until > now())))).*
  from public.profiles p where p.id = auth.uid()
$$;
