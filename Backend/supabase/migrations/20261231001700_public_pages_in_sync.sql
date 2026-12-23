-- Tells a person's own devices which of their pages are public, so a new phone
-- shows them as public (Chris, 2026-12-23). Replaces one function; no table or
-- existing row changes, and nothing becomes public or private.
-- To undo: run my_changes from 20261231000100_master_set_pages.sql again.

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
    -- All of them, whatever `since` is: publishing isn't an edit, so it doesn't
    -- change updated_at.
    'publicPages', coalesce((
      select jsonb_agg(p.id order by p.id) from public.pages p
      where p.owner_id = auth.uid() and p.visibility = 'public' and p.deleted_at is null), '[]'::jsonb),
    'serverTime', now()
  )
$$;
