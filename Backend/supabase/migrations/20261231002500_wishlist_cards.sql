-- Cards wanted on their own, without a page (Chris, 2026-12-24), so the
-- wishlist follows the account to a new phone. Cards wanted on a page already
-- sync with the page. Private: only its owner reaches it, only through the two
-- functions below, and nothing public reads this table.
-- No existing row or function changes.
-- To undo: drop function public.my_wishlist_cards(timestamptz);
--          drop function public.sync_wishlist_cards(jsonb);
--          drop table public.wishlist_cards;

create table public.wishlist_cards (
  owner_id uuid not null references public.profiles(id) on delete cascade,
  printing_key text not null check (char_length(printing_key) between 1 and 200),
  card jsonb not null check (octet_length(card::text) <= 4000),
  -- False once it's taken off. Kept so other devices hear about it.
  wanted boolean not null,
  added_at timestamptz not null,
  -- When the server wrote it: what other devices ask for.
  changed_at timestamptz not null default now(),
  primary key (owner_id, printing_key)
);
create index wishlist_cards_changed on public.wishlist_cards (owner_id, changed_at);

alter table public.wishlist_cards enable row level security;
revoke all on public.wishlist_cards from public, anon, authenticated;
grant all on public.wishlist_cards to service_role;
create policy "Owners see their wishlist cards" on public.wishlist_cards
  for select using (owner_id = auth.uid());

-- Uploads changes: {"cards": [{"key", "card", "wanted", "addedAt"}]}
-- Devices download first and send only what changed there, so the last upload
-- wins. Returns 'saved' or 'full'.
create function public.sync_wishlist_cards(payload jsonb) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'P0001';
  end if;
  if jsonb_array_length(payload -> 'cards') > 2000 then return 'full'; end if;
  -- One upload per person at a time, so two devices can't miss each other.
  perform pg_advisory_xact_lock(hashtextextended('wishlist_cards ' || me::text, 0));
  -- Far more than a wishlist; only stops runaway use.
  if (select count(*) from public.wishlist_cards c where c.owner_id = me)
     + (select count(distinct i ->> 'key') from jsonb_array_elements(payload -> 'cards') i
        where not exists (select 1 from public.wishlist_cards c
                          where c.owner_id = me and c.printing_key = i ->> 'key')) > 50000 then
    return 'full';
  end if;

  insert into public.wishlist_cards (owner_id, printing_key, card, wanted, added_at, changed_at)
  select distinct on (i ->> 'key') me, i ->> 'key',
    case when (i ->> 'wanted')::boolean then coalesce(i -> 'card', '{}'::jsonb) else '{}'::jsonb end,
    (i ->> 'wanted')::boolean,
    least((i ->> 'addedAt')::timestamptz, clock_timestamp()), clock_timestamp()
  from jsonb_array_elements(payload -> 'cards') i
  order by i ->> 'key', (i ->> 'wanted')::boolean desc
  on conflict (owner_id, printing_key) do update set
    card = excluded.card, wanted = excluded.wanted,
    added_at = excluded.added_at, changed_at = excluded.changed_at;
  return 'saved';
end;
$$;

-- The caller's cards that changed since `since`, or all of them.
-- Five minutes of overlap covers uploads that were still finishing.
create function public.my_wishlist_cards(since timestamptz default null) returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'serverTime', now(),
    'cards', coalesce(jsonb_agg(jsonb_build_object(
      'key', c.printing_key, 'wanted', c.wanted, 'addedAt', c.added_at,
      'card', case when c.wanted then c.card end
    ) order by c.printing_key), '[]'::jsonb)
  )
  from public.wishlist_cards c
  where c.owner_id = auth.uid() and (since is null or c.changed_at > since - interval '5 minutes')
$$;

revoke all on function public.sync_wishlist_cards(jsonb), public.my_wishlist_cards(timestamptz) from public, anon;
grant execute on function public.sync_wishlist_cards(jsonb), public.my_wishlist_cards(timestamptz) to authenticated;
