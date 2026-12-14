-- 16-pocket (4x4) pages, the fourth layout in the PRD (Pages: 2x2, 3x3, 3x4
-- and 4x4). Layout checks and every pocket count now come from one function,
-- so a fifth layout would change one place.

create or replace function public.layout_capacity(layout text)
returns integer
language sql
immutable
set search_path = ''
as $$
  select case layout when 'pocket4' then 4 when 'pocket9' then 9 when 'pocket12' then 12 when 'pocket16' then 16 end;
$$;

alter table public.binders drop constraint if exists binders_default_layout_check;
alter table public.binders add constraint binders_default_layout_check
  check (default_layout in ('pocket4', 'pocket9', 'pocket12', 'pocket16'));
alter table public.pages drop constraint if exists pages_layout_check;
alter table public.pages add constraint pages_layout_check
  check (layout in ('pocket4', 'pocket9', 'pocket12', 'pocket16'));

-- As in 20261210000000_accounts_and_sync.sql, with the pocket count from layout_capacity.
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
  capacity := public.layout_capacity(grid->>'layout');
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

-- As in 20261211000000_publishing_and_discovery.sql, with the pocket count from layout_capacity
-- (it said 12 for anything that wasn't 4 or 9).
create or replace view public.public_page_cards
with (security_invoker = true)
as
select
  p.id,
  p.owner_id as creator_id,
  pr.username as creator_username,
  p.title,
  p.description,
  p.tags,
  p.layout,
  p.published_at,
  p.save_count,
  p.like_count,
  p.is_seed,
  p.source_creator_id,
  src.username as source_creator_username,
  s.filled,
  s.owned,
  s.languages,
  public.layout_capacity(p.layout) as capacity,
  jsonb_build_object('layout', p.layout, 'slots', s.slots) as grid,
  public.page_score(p.save_count, p.like_count, p.published_at, s.filled,
    public.layout_capacity(p.layout),
    cardinality(p.tags) > 0, p.report_count) as score
from public.pages p
join public.profiles pr on pr.id = p.owner_id
left join public.profiles src on src.id = p.source_creator_id
cross join lateral (
  select
    count(*) filter (where sl.state <> 'empty')::integer as filled,
    count(*) filter (where sl.state = 'owned')::integer as owned,
    coalesce(array_agg(distinct sl.card_snapshot->>'language') filter (where sl.card_snapshot is not null), '{}') as languages,
    coalesce(jsonb_agg(jsonb_build_object('card', sl.card_snapshot, 'state', sl.state) order by sl.position), '[]'::jsonb) as slots
  from public.slots sl where sl.page_id = p.id
) s
where p.visibility = 'public' and p.deleted_at is null and p.moderation_status = 'visible';

-- As in 20261224000000_share_links.sql, with the pocket count from layout_capacity.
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
    'capacity', public.layout_capacity(p.layout),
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
