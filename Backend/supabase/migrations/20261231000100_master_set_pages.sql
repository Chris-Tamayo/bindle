-- Master set pages (Chris, 2026-12-22): the free plan is 20 pages plus one
-- master set, so a page has to say which it is on every device. Master set
-- pages also stay out of Discover. Existing pages are untouched: they start as
-- the user's own, and the app marks its master set pages on the next sync.
-- To undo: restore the three functions from the files named below, then
-- alter table public.pages drop column is_set_page;

alter table public.pages add column is_set_page boolean not null default false;
grant insert (is_set_page), update (is_set_page) on public.pages to authenticated;

-- As in 20261225000000_sixteen_pocket_pages.sql, plus is_set_page.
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

  insert into public.pages (id, binder_id, owner_id, title, description, layout, tags, sort_order, updated_at, is_set_page)
  values (
    page_uuid, (payload->>'binderId')::uuid, me, payload->>'title', coalesce(payload->>'description', ''),
    grid->>'layout',
    coalesce(array(select jsonb_array_elements_text(payload->'tags')), '{}'),
    coalesce((payload->>'sortOrder')::integer, 0), incoming_at,
    -- Older apps don't send it; keep what's there.
    coalesce((payload->>'isSetPage')::boolean, existing.is_set_page, false)
  )
  on conflict (id) do update set
    binder_id = excluded.binder_id, title = excluded.title, description = excluded.description,
    layout = excluded.layout, tags = excluded.tags, sort_order = excluded.sort_order,
    updated_at = excluded.updated_at, is_set_page = excluded.is_set_page, deleted_at = null;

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

-- As in 20261212000000_likes_saves_notifications.sql, plus isSetPage.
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
        'sourcePageId', p.source_page_id, 'isSetPage', p.is_set_page,
        'sourceCreatorUsername', (select pr.username from public.profiles pr where pr.id = p.source_creator_id),
        'grid', jsonb_build_object('layout', p.layout, 'slots', coalesce((
          select jsonb_agg(jsonb_build_object('card', s.card_snapshot, 'state', s.state) order by s.position)
          from public.slots s where s.page_id = p.id), '[]'::jsonb))) order by p.updated_at)
      from public.pages p where p.owner_id = auth.uid() and p.updated_at > since), '[]'::jsonb),
    'serverTime', now()
  )
$$;

-- As in 20261214000000_moderation.sql, plus the master set rule.
create or replace function public.publish_page(target uuid)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  page public.pages;
  published timestamptz;
  problem text;
begin
  if me is null then raise exception 'Sign in to publish.' using errcode = 'P0001'; end if;
  perform public.assert_active();
  select * into page from public.pages where id = target and owner_id = me and deleted_at is null;
  if not found then raise exception 'Page not found.' using errcode = 'P0001'; end if;
  if (select username from public.profiles where id = me) is null then
    raise exception 'Choose a username before publishing.' using errcode = 'P0001';
  end if;
  if page.is_set_page then
    raise exception 'Master set pages stay out of Discover.' using errcode = 'P0001';
  end if;
  if btrim(page.title) = '' then raise exception 'Add a title before publishing.' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.slots where page_id = target and state <> 'empty') then
    raise exception 'Add at least one card before publishing.' using errcode = 'P0001';
  end if;
  if page.moderation_status = 'removed' then
    raise exception 'This page was removed by moderation and can''t be published.' using errcode = 'P0001';
  end if;
  problem := public.content_problem(array[page.title, page.description] || page.tags);
  if problem is not null then raise exception '%', problem using errcode = 'P0001'; end if;
  if (select count(*) from public.pages where owner_id = me and published_at > now() - interval '1 day' and id <> target) >= 20 then
    raise exception 'You''ve published a lot today. Try again tomorrow.' using errcode = 'P0001';
  end if;

  update public.pages
     set visibility = 'public', published_at = coalesce(published_at, now())
   where id = target
  returning published_at into published;
  return published;
end;
$$;
