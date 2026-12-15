-- Weekly themes (PRD v1.1: "Weekly themes and theme pages"; Discover has the
-- weekly theme entry point; themes give creators a reason to publish fresh
-- pages).
--
-- Rules (decisions.md, "Weekly themes"):
-- * Admins schedule one theme at a time: a title, a short prompt and a tag,
--   for a window (normally Monday to Monday, UTC). Windows never overlap.
-- * A page is in a theme when it carries the theme's tag and was first
--   published inside the theme's window. Fresh pages only: tagging an old
--   page doesn't enter it. Seed pages never count.
-- * Anyone can read themes that have started. Future themes stay hidden
--   until they start. Nobody writes the table directly: admins go through
--   schedule_theme, the service role through anything.
-- * Theme pages come from public_page_cards, so held, removed, private and
--   deleted pages never show, and the viewer's blocks apply.

create table public.weekly_themes (
  id uuid primary key default gen_random_uuid(),
  tag text not null unique check (tag ~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$'),
  title text not null check (char_length(btrim(title)) between 3 and 60),
  prompt text not null default '' check (char_length(prompt) <= 280),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  check (ends_at > starts_at and ends_at <= starts_at + interval '31 days')
);
create index weekly_themes_window on public.weekly_themes (starts_at, ends_at);
-- Theme pages look pages up by tag.
create index if not exists pages_tags on public.pages using gin (tags);

alter table public.weekly_themes enable row level security;
create policy "Started themes are readable" on public.weekly_themes
  for select to anon, authenticated using (starts_at <= now());
grant select on public.weekly_themes to anon, authenticated;
grant all on public.weekly_themes to service_role;

-- Themes with their page counts -----------------------------------------------------
-- The running theme first (if any), then earlier ones, newest first.
create or replace function public.recent_themes(page_size integer default 8)
returns table (
  id uuid, tag text, title text, prompt text, starts_at timestamptz, ends_at timestamptz,
  page_count integer, is_current boolean
)
language sql
stable
security invoker
set search_path = ''
as $$
  select t.id, t.tag, t.title, t.prompt, t.starts_at, t.ends_at,
         (select count(*)::integer from public.public_page_cards c
           where t.tag = any (c.tags) and not c.is_seed
             and c.published_at >= t.starts_at and c.published_at < t.ends_at
             and not exists (select 1 from public.blocks b
                             where b.blocker_id = auth.uid() and b.blocked_id = c.creator_id)) as page_count,
         now() < t.ends_at as is_current
  from public.weekly_themes t
  where t.starts_at <= now()
  order by t.starts_at desc
  limit least(greatest(page_size, 1), 52)
$$;

-- A theme's pages: most saved first ('saves') or newest first ('newest').
create or replace function public.theme_pages(
  theme uuid,
  sort text default 'saves',
  page_size integer default 20,
  page_offset integer default 0
)
returns table (
  id uuid, creator_id uuid, creator_username text, title text, tags text[], layout text,
  published_at timestamptz, save_count integer, like_count integer, is_seed boolean,
  source_creator_username text, filled integer, owned integer, languages text[], capacity integer,
  grid jsonb, score double precision
)
language sql
stable
security invoker
set search_path = ''
as $$
  select c.id, c.creator_id, c.creator_username, c.title, c.tags, c.layout, c.published_at,
         c.save_count, c.like_count, c.is_seed, c.source_creator_username, c.filled, c.owned,
         c.languages, c.capacity, c.grid, c.score
  from public.weekly_themes t
  join public.public_page_cards c
    on t.tag = any (c.tags) and not c.is_seed
   and c.published_at >= t.starts_at and c.published_at < t.ends_at
  where t.id = theme and t.starts_at <= now()
    and not exists (select 1 from public.blocks b
                    where b.blocker_id = auth.uid() and b.blocked_id = c.creator_id)
  order by
    case when sort = 'saves' then c.save_count end desc nulls last,
    case when sort = 'saves' then c.like_count end desc nulls last,
    case when sort = 'newest' then c.published_at end desc nulls last,
    c.score desc, c.published_at desc
  limit least(greatest(page_size, 1), 50)
  offset greatest(page_offset, 0)
$$;

grant execute on function public.recent_themes(integer), public.theme_pages(uuid, text, integer, integer)
  to anon, authenticated;

-- Scheduling (admins only) -----------------------------------------------------------
-- Adds a theme for a window that overlaps no other. Returns the new id.
create or replace function public.schedule_theme(
  theme_tag text,
  theme_title text,
  theme_prompt text,
  starts timestamptz,
  ends timestamptz
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  created uuid;
  problem text;
begin
  perform public.assert_admin();
  problem := public.content_problem(array[theme_tag, theme_title, theme_prompt]);
  if problem is not null then raise exception '%', problem using errcode = 'P0001'; end if;
  if exists (select 1 from public.weekly_themes t where t.starts_at < ends and starts < t.ends_at) then
    raise exception 'Another theme already runs in that window.' using errcode = 'P0001';
  end if;
  insert into public.weekly_themes (tag, title, prompt, starts_at, ends_at, created_by)
  values (lower(btrim(theme_tag)), btrim(theme_title), btrim(coalesce(theme_prompt, '')), starts, ends, auth.uid())
  returning id into created;
  return created;
end;
$$;

revoke all on function public.schedule_theme(text, text, text, timestamptz, timestamptz) from public, anon;
grant execute on function public.schedule_theme(text, text, text, timestamptz, timestamptz) to authenticated;
