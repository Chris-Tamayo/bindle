-- Cards a person owns, once each, whatever pages show them (Chris,
-- 2026-12-23): owning a card marks it owned on every page and binder. Private:
-- only its owner reaches it, only through the two functions below, and
-- nothing public reads this table.
-- No existing row or function changes.
-- To undo: drop function public.my_owned_cards(timestamptz);
--          drop function public.sync_owned_cards(jsonb);
--          drop table public.owned_cards;

create table public.owned_cards (
  owner_id uuid not null references public.profiles(id) on delete cascade,
  printing_key text not null check (char_length(printing_key) between 1 and 200),
  card jsonb not null check (octet_length(card::text) <= 4000),
  -- False once it's marked wanted. Kept so other devices hear about it.
  owned boolean not null,
  condition text check (condition in ('NM', 'LP', 'MP', 'HP', 'DMG')),
  -- When it was changed on the device: decides which change wins.
  edited_at timestamptz not null,
  -- When the server wrote it: what other devices ask for.
  changed_at timestamptz not null default now(),
  primary key (owner_id, printing_key)
);
create index owned_cards_changed on public.owned_cards (owner_id, changed_at);

alter table public.owned_cards enable row level security;
revoke all on public.owned_cards from public, anon, authenticated;
grant all on public.owned_cards to service_role;
create policy "Owners see their owned cards" on public.owned_cards
  for select using (owner_id = auth.uid());

-- Uploads changes: {"cards": [{"key", "card", "owned", "condition", "editedAt"}]}
-- For each card the later change wins, and a tie keeps the card owned.
-- Returns 'saved' or 'full'.
create function public.sync_owned_cards(payload jsonb) returns text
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
  perform pg_advisory_xact_lock(hashtextextended('owned_cards ' || me::text, 0));
  -- Far more than a collection; only stops runaway use.
  if (select count(*) from public.owned_cards c where c.owner_id = me)
     + (select count(distinct i ->> 'key') from jsonb_array_elements(payload -> 'cards') i
        where not exists (select 1 from public.owned_cards c
                          where c.owner_id = me and c.printing_key = i ->> 'key')) > 50000 then
    return 'full';
  end if;

  insert into public.owned_cards as c (owner_id, printing_key, card, owned, condition, edited_at, changed_at)
  select distinct on (i ->> 'key') me, i ->> 'key',
    case when (i ->> 'owned')::boolean then coalesce(i -> 'card', '{}'::jsonb) else '{}'::jsonb end,
    (i ->> 'owned')::boolean,
    case when (i ->> 'owned')::boolean then i ->> 'condition' end,
    -- A device with its clock ahead can't win forever.
    least((i ->> 'editedAt')::timestamptz, clock_timestamp()), clock_timestamp()
  from jsonb_array_elements(payload -> 'cards') i
  order by i ->> 'key', (i ->> 'editedAt')::timestamptz desc, (i ->> 'owned')::boolean desc
  on conflict (owner_id, printing_key) do update set
    card = excluded.card, owned = excluded.owned, condition = excluded.condition,
    edited_at = excluded.edited_at, changed_at = excluded.changed_at
  where excluded.edited_at > c.edited_at
     or (excluded.edited_at = c.edited_at and (excluded.owned or not c.owned));

  -- Where an earlier change here won, it's news to the device that sent
  -- these, so it goes out again.
  update public.owned_cards c set changed_at = clock_timestamp()
  from jsonb_array_elements(payload -> 'cards') i
  where c.owner_id = me and c.printing_key = i ->> 'key' and c.owned <> (i ->> 'owned')::boolean;
  return 'saved';
end;
$$;

-- The caller's cards that changed since `since`, or all of them.
-- Five minutes of overlap covers uploads that were still finishing.
create function public.my_owned_cards(since timestamptz default null) returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'serverTime', now(),
    'cards', coalesce(jsonb_agg(jsonb_build_object(
      'key', c.printing_key, 'owned', c.owned, 'condition', c.condition, 'editedAt', c.edited_at,
      'card', case when c.owned then c.card end
    ) order by c.printing_key), '[]'::jsonb)
  )
  from public.owned_cards c
  where c.owner_id = auth.uid() and (since is null or c.changed_at > since - interval '5 minutes')
$$;

revoke all on function public.sync_owned_cards(jsonb), public.my_owned_cards(timestamptz) from public, anon;
grant execute on function public.sync_owned_cards(jsonb), public.my_owned_cards(timestamptz) to authenticated;
