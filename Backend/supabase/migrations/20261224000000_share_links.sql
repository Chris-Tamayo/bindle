-- Share links: send a binder or a page to anyone as a link
-- (https://mybinder.tamago.studio/s/?t=<token>). No friends or follows.
--
-- Rules (decisions.md, "Share links"):
-- * Only the owner makes a link, and only for a binder or page that synced.
-- * Anyone with the link can view it, signed in or not, published or not.
--   A link is the owner choosing to show it to someone. Sharing never makes a
--   page public: it stays out of Discover, search and profiles.
-- * A binder link shows the binder's live pages. Pages moderation held or
--   removed never show, in a binder or on their own.
-- * One active link per binder or page. Stop sharing revokes it, and sharing
--   again makes a new token, so the old link stays dead.
-- * The table has RLS with no policies: every read and write goes through the
--   functions below, which return only the fields a viewer may see.

create table public.share_links (
  token text primary key check (token ~ '^[A-Za-z0-9]{12,32}$'),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('binder', 'page')),
  target_id uuid not null,
  created_at timestamptz not null default now(),
  revoked_at timestamptz
);
create unique index share_links_active on public.share_links (kind, target_id) where revoked_at is null;
create index share_links_owner on public.share_links (owner_id);

alter table public.share_links enable row level security;
grant all on public.share_links to service_role;

-- 16 characters of base62 from two random UUIDs (about 95 random bits),
-- skipping the bytes that hold the UUID version and variant.
create or replace function public.new_share_token()
returns text
language sql
volatile
set search_path = ''
as $$
  select string_agg(
           substr('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789', (get_byte(b, i) % 62) + 1, 1),
           '' order by n)
  from (select uuid_send(gen_random_uuid()) || uuid_send(gen_random_uuid()) as b) r
  cross join lateral (
    select row_number() over (order by i) as n, i
    from generate_series(0, 31) i
    where i % 16 not in (6, 8)
    order by i
    limit 16
  ) picks
$$;

-- The caller's link for a binder or page they own, made on first use.
create or replace function public.create_share_link(kind text, target uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  existing text;
  made text;
begin
  if me is null then raise exception 'Sign in to share.' using errcode = 'P0001'; end if;
  if kind = 'binder' then
    perform 1 from public.binders where id = target and owner_id = me and deleted_at is null;
  elsif kind = 'page' then
    perform 1 from public.pages where id = target and owner_id = me and deleted_at is null;
  else
    raise exception 'unknown kind %', kind;
  end if;
  if not found then
    raise exception 'This hasn''t synced yet. Try again in a moment.' using errcode = 'P0001';
  end if;

  select token into existing from public.share_links l
   where l.kind = create_share_link.kind and l.target_id = target and l.revoked_at is null;
  if existing is not null then return existing; end if;

  -- 20 links a day per user (PRD: Anti-gaming, same limit as publishing).
  if (select count(*) from public.share_links where owner_id = me and created_at > now() - interval '1 day') >= 20 then
    raise exception 'You''ve made a lot of links today. Try again tomorrow.' using errcode = 'P0001';
  end if;

  made := public.new_share_token();
  insert into public.share_links (token, owner_id, kind, target_id) values (made, me, kind, target);
  return made;
exception when unique_violation then
  -- Two devices shared at once: hand back the one that won.
  select token into existing from public.share_links l
   where l.kind = create_share_link.kind and l.target_id = target and l.revoked_at is null;
  return existing;
end;
$$;

-- Turns the caller's link off. The token is never reused.
create or replace function public.stop_sharing(kind text, target uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = 'P0001'; end if;
  update public.share_links l set revoked_at = now()
   where l.kind = stop_sharing.kind and l.target_id = target and l.owner_id = auth.uid() and l.revoked_at is null;
end;
$$;

-- One shared page as viewers see it: cards and owned/wanted, no card bank,
-- no counts beyond completion.
create or replace function public.shared_page_json(p public.pages)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'id', p.id,
    'title', p.title,
    'layout', p.layout,
    'filled', s.filled,
    'owned', s.owned,
    'capacity', case p.layout when 'pocket4' then 4 when 'pocket9' then 9 else 12 end,
    'grid', jsonb_build_object('layout', p.layout, 'slots', s.slots)
  )
  from (
    select
      count(*) filter (where sl.state <> 'empty')::integer as filled,
      count(*) filter (where sl.state = 'owned')::integer as owned,
      coalesce(jsonb_agg(jsonb_build_object('card', sl.card_snapshot, 'state', sl.state) order by sl.position), '[]'::jsonb) as slots
    from public.slots sl where sl.page_id = p.id
  ) s
$$;

-- What a link shows, for anyone holding it. Null when the link is unknown,
-- stopped, or what it pointed at is gone.
create or replace function public.shared_item(token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  link public.share_links;
  owner_name text;
  binder public.binders;
  page public.pages;
begin
  select * into link from public.share_links l where l.token = shared_item.token and l.revoked_at is null;
  if not found then return null; end if;
  select username into owner_name from public.profiles where id = link.owner_id;

  if link.kind = 'page' then
    select * into page from public.pages
     where id = link.target_id and owner_id = link.owner_id and deleted_at is null and moderation_status = 'visible';
    if not found then return null; end if;
    return jsonb_build_object(
      'kind', 'page', 'token', link.token, 'id', page.id, 'title', page.title,
      'description', page.description, 'ownerUsername', owner_name,
      'pages', jsonb_build_array(public.shared_page_json(page))
    );
  end if;

  select * into binder from public.binders
   where id = link.target_id and owner_id = link.owner_id and deleted_at is null;
  if not found then return null; end if;
  return jsonb_build_object(
    'kind', 'binder', 'token', link.token, 'id', binder.id, 'title', binder.title,
    'description', binder.description, 'ownerUsername', owner_name,
    'pages', coalesce((
      select jsonb_agg(public.shared_page_json(p) order by p.sort_order, p.created_at)
      from public.pages p
      where p.binder_id = binder.id and p.owner_id = link.owner_id
        and p.deleted_at is null and p.moderation_status = 'visible'
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.new_share_token(), public.shared_page_json(public.pages) from public, anon, authenticated;
revoke all on function public.create_share_link(text, uuid), public.stop_sharing(text, uuid) from public, anon;
grant execute on function public.create_share_link(text, uuid), public.stop_sharing(text, uuid) to authenticated;
revoke all on function public.shared_item(text) from public;
grant execute on function public.shared_item(text) to anon, authenticated;
