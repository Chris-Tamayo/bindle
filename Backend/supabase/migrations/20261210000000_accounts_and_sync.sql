-- Phase 3: profiles, cloud binders/pages/slots, blocks, account deletion
-- (PRD: accounts and sync, Data model). Private pages are never readable by
-- anyone but their owner; that is enforced here with RLS, not in the app.

-- Profiles ------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text,
  display_name text,
  avatar_url text,
  language_preference text not null default 'en' check (language_preference in ('en', 'ja', 'both')),
  is_pro boolean not null default false,
  username_changed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint username_format check (username is null or username ~ '^[a-z0-9_]{3,20}$')
);
create unique index profiles_username_unique on public.profiles (username) where username is not null;

-- A profile row for every new auth user.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id) on conflict do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Words a username may not contain: impersonation of the app, rights holders
-- and staff, plus a short profanity list. Extended by moderation (Phase 7).
create table public.blocked_username_terms (
  term text primary key,
  reason text not null check (reason in ('impersonation', 'profanity'))
);
insert into public.blocked_username_terms (term, reason) values
  ('admin', 'impersonation'), ('bindle', 'impersonation'), ('support', 'impersonation'),
  ('official', 'impersonation'), ('moderator', 'impersonation'), ('staff', 'impersonation'),
  ('pokemon', 'impersonation'), ('nintendo', 'impersonation'), ('gamefreak', 'impersonation'),
  ('creatures', 'impersonation'), ('tcgplayer', 'impersonation'), ('ebay', 'impersonation'),
  ('fuck', 'profanity'), ('shit', 'profanity'), ('cunt', 'profanity'), ('bitch', 'profanity'),
  ('nigger', 'profanity'), ('faggot', 'profanity'), ('rape', 'profanity'), ('nazi', 'profanity');

-- Reason a username is unavailable, or null when it can be claimed by `for_user`.
create or replace function public.username_problem(candidate text, for_user uuid default null)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when candidate is null or candidate !~ '^[a-z0-9_]{3,20}$'
      then 'Use 3-20 lowercase letters, numbers or underscores.'
    when exists (
      select 1 from public.blocked_username_terms t
      where replace(candidate, '_', '') like '%' || t.term || '%'
    ) then 'That username isn''t allowed.'
    when exists (
      select 1 from public.profiles p
      where p.username = candidate and p.id is distinct from for_user
    ) then 'That username is taken.'
    else null
  end
$$;

-- Sets the caller's username. Changeable once every 30 days after the first.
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

  if current_profile.username is not null
     and current_profile.username_changed_at > now() - interval '30 days' then
    raise exception 'You can change your username again after %',
      to_char(current_profile.username_changed_at + interval '30 days', 'Mon DD')
      using errcode = 'P0001';
  end if;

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

alter table public.profiles enable row level security;
-- Profiles are public for attribution (username, display name, avatar).
-- Writes only through claim_username / update_my_profile.
create policy "Profiles are readable" on public.profiles for select to anon, authenticated using (true);
grant select (id, username, display_name, avatar_url, created_at) on public.profiles to anon, authenticated;
grant select on public.profiles to service_role;
grant all on public.profiles to service_role;

create or replace function public.my_profile()
returns public.profiles
language sql
stable
security definer
set search_path = ''
as $$
  select * from public.profiles where id = auth.uid()
$$;

revoke all on function public.my_profile() from public, anon;
revoke all on function public.claim_username(text) from public, anon;
revoke all on function public.username_problem(text, uuid) from public;
grant execute on function public.my_profile() to authenticated;
grant execute on function public.claim_username(text) to authenticated;
grant execute on function public.username_problem(text, uuid) to authenticated;

-- Binders, pages, slots -----------------------------------------------------
-- IDs are generated on the device (the same UUIDs SwiftData uses), so a
-- first-sign-in upload adds rows and can never overwrite another device's.

create table public.binders (
  id uuid primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 80),
  description text not null default '' check (char_length(description) <= 500),
  default_layout text not null default 'pocket9' check (default_layout in ('pocket4', 'pocket9', 'pocket12')),
  language_focus text not null default 'en' check (language_focus in ('en', 'ja', 'both')),
  sort_order integer not null default 0,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index binders_owner on public.binders (owner_id, updated_at);

create table public.pages (
  id uuid primary key,
  binder_id uuid not null references public.binders (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 80),
  description text not null default '' check (char_length(description) <= 500),
  layout text not null default 'pocket9' check (layout in ('pocket4', 'pocket9', 'pocket12')),
  visibility text not null default 'private' check (visibility in ('private', 'public')),
  tags text[] not null default '{}',
  sort_order integer not null default 0,
  source_page_id uuid references public.pages (id) on delete set null,
  source_creator_id uuid references public.profiles (id) on delete set null,
  published_at timestamptz,
  save_count integer not null default 0,
  like_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index pages_owner on public.pages (owner_id, updated_at);
create index pages_binder on public.pages (binder_id, sort_order);
create index pages_public on public.pages (published_at desc) where visibility = 'public' and deleted_at is null;

create table public.slots (
  id uuid primary key default gen_random_uuid(),
  page_id uuid not null references public.pages (id) on delete cascade,
  position integer not null check (position between 0 and 15),
  card_id uuid references public.cards (id) on delete set null,
  -- Card as the device saw it, so fixture cards and cards missing from the
  -- catalog still render. card_id is set when the card is a catalog card.
  card_snapshot jsonb,
  state text not null check (state in ('empty', 'wanted', 'owned')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (page_id, position),
  constraint slot_card_matches_state check ((state = 'empty') = (card_snapshot is null))
);
create index slots_card on public.slots (card_id) where card_id is not null;

create table public.blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

alter table public.binders enable row level security;
alter table public.pages enable row level security;
alter table public.slots enable row level security;
alter table public.blocks enable row level security;

-- Binders are always private to their owner.
create policy "Owners manage their binders" on public.binders for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- Owners see all their pages. Everyone else sees only live public pages from
-- creators they have not blocked. Publishing itself arrives in Phase 4.
create policy "Owners manage their pages" on public.pages for all to authenticated
  using (owner_id = auth.uid())
  with check (
    owner_id = auth.uid()
    and exists (select 1 from public.binders b where b.id = binder_id and b.owner_id = auth.uid())
  );
create policy "Public pages are readable" on public.pages for select to anon, authenticated
  using (
    visibility = 'public' and deleted_at is null
    and not exists (select 1 from public.blocks b where b.blocker_id = auth.uid() and b.blocked_id = pages.owner_id)
  );

create policy "Slots follow their page" on public.slots for select to anon, authenticated
  using (exists (select 1 from public.pages p where p.id = slots.page_id));
create policy "Owners manage their slots" on public.slots for all to authenticated
  using (exists (select 1 from public.pages p where p.id = slots.page_id and p.owner_id = auth.uid()))
  with check (exists (select 1 from public.pages p where p.id = slots.page_id and p.owner_id = auth.uid()));

create policy "Users manage their blocks" on public.blocks for all to anon, authenticated
  using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());

grant select, insert, update, delete on public.binders, public.slots, public.blocks to authenticated;
-- Pages: clients may write only these columns. Visibility, counters and
-- attribution change only through publish / save functions (Phase 4-5).
grant select, delete on public.pages to authenticated;
grant insert (id, binder_id, owner_id, title, description, layout, tags, sort_order, updated_at, deleted_at)
  on public.pages to authenticated;
grant update (binder_id, title, description, layout, tags, sort_order, updated_at, deleted_at)
  on public.pages to authenticated;
-- anon needs blocks for the public-page policy; RLS shows it no rows.
grant select on public.pages, public.slots, public.blocks to anon;
grant all on public.binders, public.pages, public.slots, public.blocks to service_role;

-- Sync ----------------------------------------------------------------------

-- Upserts a binder the caller owns. Payload:
-- { id, title, description, defaultLayout, languageFocus, sortOrder, archivedAt, updatedAt }
-- Last writer wins by updatedAt; an older write is ignored and reported.
create or replace function public.sync_binder(payload jsonb)
returns text
language plpgsql
security invoker
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  incoming_at timestamptz := coalesce((payload->>'updatedAt')::timestamptz, now());
  existing public.binders;
begin
  if me is null then raise exception 'sign in required' using errcode = '42501'; end if;
  select * into existing from public.binders where id = (payload->>'id')::uuid;
  if found and existing.updated_at > incoming_at then return 'stale'; end if;

  insert into public.binders (id, owner_id, title, description, default_layout, language_focus, sort_order, archived_at, updated_at)
  values (
    (payload->>'id')::uuid, me,
    payload->>'title', coalesce(payload->>'description', ''),
    coalesce(payload->>'defaultLayout', 'pocket9'), coalesce(payload->>'languageFocus', 'en'),
    coalesce((payload->>'sortOrder')::integer, 0), (payload->>'archivedAt')::timestamptz, incoming_at
  )
  on conflict (id) do update set
    title = excluded.title, description = excluded.description,
    default_layout = excluded.default_layout, language_focus = excluded.language_focus,
    sort_order = excluded.sort_order, archived_at = excluded.archived_at,
    updated_at = excluded.updated_at, deleted_at = null;
  return 'saved';
end;
$$;

-- Upserts a page and replaces its slots. Payload:
-- { id, binderId, title, description, tags, sortOrder, updatedAt,
--   grid: { layout, slots: [ { card: {...} | null, state } ] } }
create or replace function public.sync_page(payload jsonb)
returns text
language plpgsql
security invoker
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  page_uuid uuid := (payload->>'id')::uuid;
  incoming_at timestamptz := coalesce((payload->>'updatedAt')::timestamptz, now());
  existing public.pages;
  grid jsonb := payload->'grid';
  capacity integer;
begin
  if me is null then raise exception 'sign in required' using errcode = '42501'; end if;
  capacity := case grid->>'layout' when 'pocket4' then 4 when 'pocket9' then 9 when 'pocket12' then 12 end;
  if capacity is null then raise exception 'unknown layout %', grid->>'layout'; end if;
  if jsonb_array_length(coalesce(grid->'slots', '[]'::jsonb)) > capacity then
    raise exception 'too many slots for %', grid->>'layout';
  end if;

  select * into existing from public.pages where id = page_uuid;
  if found and existing.updated_at > incoming_at then return 'stale'; end if;

  insert into public.pages (id, binder_id, owner_id, title, description, layout, tags, sort_order, updated_at)
  values (
    page_uuid, (payload->>'binderId')::uuid, me, payload->>'title', coalesce(payload->>'description', ''),
    grid->>'layout',
    coalesce(array(select jsonb_array_elements_text(payload->'tags')), '{}'),
    coalesce((payload->>'sortOrder')::integer, 0), incoming_at
  )
  on conflict (id) do update set
    binder_id = excluded.binder_id, title = excluded.title, description = excluded.description,
    layout = excluded.layout, tags = excluded.tags, sort_order = excluded.sort_order,
    updated_at = excluded.updated_at, deleted_at = null;

  delete from public.slots where page_id = page_uuid;
  insert into public.slots (page_id, position, card_id, card_snapshot, state)
  select page_uuid,
         (s.ordinality - 1)::integer,
         (select c.id from public.cards c where c.id::text = s.value->'card'->>'id'
            or (c.tcgdex_id = coalesce(s.value->'card'->>'tcgdexId', s.value->'card'->>'id')
                and c.language = s.value->'card'->>'language') limit 1),
         case when jsonb_typeof(s.value->'card') = 'object' then s.value->'card' end,
         case when jsonb_typeof(s.value->'card') = 'object' then coalesce(nullif(s.value->>'state', 'empty'), 'wanted') else 'empty' end
  from jsonb_array_elements(coalesce(grid->'slots', '[]'::jsonb)) with ordinality as s(value, ordinality);
  return 'saved';
end;
$$;

-- Soft delete so other devices learn about it on their next sync.
create or replace function public.delete_synced(kind text, target uuid, deleted timestamptz default now())
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'sign in required' using errcode = '42501'; end if;
  if kind = 'binder' then
    update public.binders set deleted_at = deleted, updated_at = deleted where id = target;
    update public.pages set deleted_at = deleted, updated_at = deleted where binder_id = target;
  elsif kind = 'page' then
    update public.pages set deleted_at = deleted, updated_at = deleted where id = target;
  else
    raise exception 'unknown kind %', kind;
  end if;
end;
$$;

-- Everything of the caller's that changed after `since`, tombstones included.
create or replace function public.my_changes(since timestamptz default '-infinity')
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'binders', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', b.id, 'title', b.title, 'description', b.description, 'defaultLayout', b.default_layout,
        'languageFocus', b.language_focus, 'sortOrder', b.sort_order, 'archivedAt', b.archived_at,
        'updatedAt', b.updated_at, 'deletedAt', b.deleted_at) order by b.updated_at)
      from public.binders b where b.owner_id = auth.uid() and b.updated_at > since), '[]'::jsonb),
    'pages', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'binderId', p.binder_id, 'title', p.title, 'description', p.description,
        'tags', to_jsonb(p.tags), 'sortOrder', p.sort_order, 'updatedAt', p.updated_at, 'deletedAt', p.deleted_at,
        'grid', jsonb_build_object('layout', p.layout, 'slots', coalesce((
          select jsonb_agg(jsonb_build_object('card', s.card_snapshot, 'state', s.state) order by s.position)
          from public.slots s where s.page_id = p.id), '[]'::jsonb))) order by p.updated_at)
      from public.pages p where p.owner_id = auth.uid() and p.updated_at > since), '[]'::jsonb),
    'serverTime', now()
  )
$$;

revoke all on function public.sync_binder(jsonb), public.sync_page(jsonb),
  public.delete_synced(text, uuid, timestamptz), public.my_changes(timestamptz) from public, anon;
grant execute on function public.sync_binder(jsonb), public.sync_page(jsonb),
  public.delete_synced(text, uuid, timestamptz), public.my_changes(timestamptz) to authenticated;

-- Account deletion (PRD: accounts and sync; App Store requirement) ----------
-- Deletes the auth user; profile, binders, pages, slots and blocks cascade.
-- Copies other users already saved keep existing; their source/creator links
-- are cleared by ON DELETE SET NULL, which removes attribution.
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'sign in required' using errcode = '42501'; end if;
  delete from auth.users where id = me;
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
