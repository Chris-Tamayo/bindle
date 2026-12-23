-- Pages outside a binder are backed up too (Chris, 2026-12-23). They're only
-- ever their owner's: such a page can't be public. No existing row changes.
-- To undo: delete from public.pages where binder_id is null, then
-- alter table public.pages drop constraint loose_pages_are_private,
--   alter column binder_id set not null;
-- and restore the policy from 20261210000000_accounts_and_sync.sql.

alter table public.pages alter column binder_id drop not null;
alter table public.pages add constraint loose_pages_are_private
  check (binder_id is not null or visibility = 'private');

-- As in 20261210000000_accounts_and_sync.sql, plus pages with no binder.
alter policy "Owners manage their pages" on public.pages
  with check (
    owner_id = auth.uid()
    and (binder_id is null
         or exists (select 1 from public.binders b where b.id = binder_id and b.owner_id = auth.uid()))
  );
