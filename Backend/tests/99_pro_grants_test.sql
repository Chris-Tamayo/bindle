-- Granted Pro: only the server side sets it, it ends by itself, and the note
-- of who and why stays private.
\set ON_ERROR_STOP 1
begin;
insert into auth.users (id, email) values
  ('88888888-8888-8888-8888-888888888801', 'Brock@example.com'),
  ('88888888-8888-8888-8888-888888888802', 'twice@example.com'),
  ('88888888-8888-8888-8888-888888888803', 'twice@example.com');
update public.profiles set username = 'brock.k' where id = '88888888-8888-8888-8888-888888888801';
create temp table checks (name text, ok boolean);
grant insert, select on checks to anon, authenticated;

create function pg_temp.refused(command text, reason text) returns boolean language plpgsql as $$
begin
  execute command;
  return false;
exception when others then
  return sqlerrm like reason;
end $$;

select set_config('request.jwt.claims',
  '{"sub": "88888888-8888-8888-8888-888888888801", "role": "authenticated"}', true);

insert into checks values ('free by default', not (public.my_profile()).is_pro);

-- An account that already had is_pro, with no date, keeps it.
update public.profiles set is_pro = true where id = '88888888-8888-8888-8888-888888888801';
insert into checks values ('existing Pro has no end', (public.my_profile()).is_pro and (public.my_profile()).pro_until is null);

select staff.grant_pro('@Brock.K', now() + interval '1 year', 'Feedback in December');
insert into checks values ('until a date', (public.my_profile()).is_pro and (public.my_profile()).pro_until = now() + interval '1 year');
insert into checks values ('the rest of the profile is unchanged', (public.my_profile()).username = 'brock.k');
select staff.grant_pro('brock@example.com', null, 'Friend');
insert into checks values ('by email, no end date', (public.my_profile()).is_pro and (public.my_profile()).pro_until is null);
update public.profiles set pro_until = now() - interval '1 second' where id = '88888888-8888-8888-8888-888888888801';
insert into checks values ('ends by itself', not (public.my_profile()).is_pro);
select staff.grant_pro('brock.k', null, 'Again');
select staff.end_pro('brock.k', 'Asked to stop');
insert into checks values ('ended', not (public.my_profile()).is_pro);
insert into checks values ('every change is noted', (select array_agg(note order by id) from staff.pro_grants)
  = array['Feedback in December', 'Friend', 'Again', 'Asked to stop']);

insert into checks values ('unknown account', pg_temp.refused($q$select staff.grant_pro('nobody_here', null, 'x')$q$, 'No account matches%'));
insert into checks values ('shared email', pg_temp.refused($q$select staff.grant_pro('twice@example.com', null, 'x')$q$, 'More than one account%'));
insert into checks values ('past date', pg_temp.refused($q$select staff.grant_pro('brock.k', now() - interval '1 day', 'x')$q$, 'The end date%'));
insert into checks values ('a note is needed', pg_temp.refused($q$select staff.grant_pro('brock.k', null, ' ')$q$, '%check constraint%'));

insert into checks
select role || ' can''t use the staff schema', not has_schema_privilege(role, 'staff', 'usage')
  and not has_table_privilege(role, 'staff.pro_grants', 'select')
  and not has_function_privilege(role, 'staff.grant_pro(text, timestamptz, text)', 'execute')
from unnest(array['anon', 'authenticated', 'service_role', 'authenticator']) role;
insert into checks
select role || ' can''t touch pro_until', not has_column_privilege(role, 'public.profiles', 'pro_until', 'select')
  and not has_column_privilege(role, 'public.profiles', 'pro_until', 'update')
  and not has_column_privilege(role, 'public.profiles', 'is_pro', 'update')
from unnest(array['anon', 'authenticated']) role;
insert into checks values ('signed out can''t load a profile', not has_function_privilege('anon', 'public.my_profile()', 'execute'));

delete from auth.users where id = '88888888-8888-8888-8888-888888888801';
insert into checks values ('deleting the account deletes its notes', not exists (select 1 from staff.pro_grants));

do $$ declare failed text; begin
  select string_agg(name, ', ') into failed from checks where not ok;
  if failed is not null then raise exception 'failed: %', failed; end if;
end $$;
rollback;
