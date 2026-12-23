-- The official MyBinder account and its starter pages for Discover
-- (Chris, 2026-12-23). Adds one account and one function; no existing row
-- changes, and it publishes nothing by itself.
--
-- * The account has no sign-in: its id is fixed here and matches nobody in
--   the user pool, so nobody can log in as it.
-- * Its pages are marked is_seed. The app shows them as "MyBinder picks", and
--   the leaderboard, Top pages and New already leave them out. Likes and saves
--   start at zero and only ever come from people.
-- * Nobody else can take "mybinder", or a name containing it.
--
-- To undo: delete from auth.users where id = '00000000-0000-4000-8000-0000000b1de0';
-- (takes the profile and its pages with it; copies people made stay theirs)
-- drop function public.publish_starter_page(jsonb);
-- delete from public.blocked_username_terms where term = 'mybinder';

insert into public.blocked_username_terms (term, reason) values ('mybinder', 'impersonation')
on conflict do nothing;

-- The trigger on auth.users adds the profile.
insert into auth.users (id) values ('00000000-0000-4000-8000-0000000b1de0') on conflict do nothing;
update public.profiles
   set username = 'mybinder', display_name = 'MyBinder', username_changed_at = now(), updated_at = now()
 where id = '00000000-0000-4000-8000-0000000b1de0';

-- Publishes one starter page, or updates it when the id exists (its likes,
-- saves and publish date stay). Backend/scripts/starter-pages.py writes the
-- calls. Payload:
-- { id, title, description, tags, layout, cards: [ { language, tcgdexId }, ... ] }
-- Cards are in pocket order and must fill the page, as Discover requires.
-- They are looked up in the catalog here, and one that's missing or has no
-- picture stops the whole page rather than leaving a gap.
create or replace function public.publish_starter_page(payload jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  mybinder constant uuid := '00000000-0000-4000-8000-0000000b1de0';
  page_uuid uuid := (payload->>'id')::uuid;
  capacity integer := public.layout_capacity(payload->>'layout');
  problem text;
begin
  if capacity is null then raise exception 'unknown layout %', payload->>'layout'; end if;
  if jsonb_array_length(payload->'cards') is distinct from capacity then
    raise exception '"%" needs exactly % cards', payload->>'title', capacity;
  end if;
  if exists (select 1 from public.pages where id = page_uuid and not (owner_id = mybinder and is_seed)) then
    raise exception 'page % is not a starter page', page_uuid;
  end if;
  select string_agg(concat_ws(' ', w.value->>'language', w.value->>'tcgdexId'), ', ') into problem
  from jsonb_array_elements(payload->'cards') w
  where not exists (
    select 1 from public.cards c
    where c.language = w.value->>'language' and c.tcgdex_id = w.value->>'tcgdexId' and c.image_base is not null
  );
  if problem is not null then raise exception '"%": not in the catalog with a picture: %', payload->>'title', problem; end if;
  problem := public.content_problem(array[payload->>'title', payload->>'description']
    || array(select jsonb_array_elements_text(payload->'tags')));
  if problem is not null then raise exception '%', problem; end if;

  insert into public.pages (id, binder_id, owner_id, title, description, layout, tags, visibility, published_at, is_seed)
  values (
    page_uuid, null, mybinder, payload->>'title', coalesce(payload->>'description', ''), payload->>'layout',
    array(select jsonb_array_elements_text(payload->'tags')), 'public', now(), true
  )
  on conflict (id) do update set
    title = excluded.title, description = excluded.description, layout = excluded.layout,
    tags = excluded.tags, visibility = 'public', updated_at = now(), deleted_at = null;

  delete from public.slots where page_id = page_uuid;
  -- The snapshot has the fields the app's CardRef stores. "wanted", because
  -- MyBinder doesn't own cards.
  insert into public.slots (page_id, position, card_id, card_snapshot, state)
  select page_uuid, (w.ordinality - 1)::integer, c.id,
         jsonb_strip_nulls(jsonb_build_object(
           'id', c.id, 'tcgdexId', c.tcgdex_id, 'name', c.name, 'setName', s.name, 'number', c.number,
           'language', c.language, 'rarity', c.rarity, 'imageBase', c.image_base)),
         'wanted'
  from jsonb_array_elements(payload->'cards') with ordinality as w(value, ordinality)
  join public.cards c on c.language = w.value->>'language' and c.tcgdex_id = w.value->>'tcgdexId'
  join public.card_sets s on s.id = c.set_id;
  return page_uuid;
end;
$$;

revoke all on function public.publish_starter_page(jsonb) from public, anon, authenticated;
grant execute on function public.publish_starter_page(jsonb) to service_role;
