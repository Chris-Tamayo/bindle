-- Card banks are backed up to the account (Chris, 2026-12-23). One row per
-- card in a bank; a bank belongs to a binder, or to a page outside a binder,
-- and is named by that id. Private: only its owner reaches it, only through
-- the two functions below, and nothing public reads this table.
-- No existing row or function changes.
-- To undo: drop function public.my_card_banks(timestamptz);
--          drop function public.sync_card_bank(jsonb);
--          drop table public.card_bank_cards;

create table public.card_bank_cards (
  owner_id uuid not null references public.profiles(id) on delete cascade,
  -- A binder or page of the owner's. Checked on every write.
  bank_id uuid not null,
  printing_key text not null check (char_length(printing_key) between 1 and 200),
  card jsonb not null check (octet_length(card::text) <= 4000),
  position integer not null default 0,
  owned boolean not null default false,
  -- The device knew the card was owned when it made this change, so removing
  -- it or marking it wanted was on purpose.
  knew_owned boolean not null default false,
  -- When it was changed on the device: decides which change wins.
  edited_at timestamptz not null,
  -- When the server wrote it: what other devices ask for.
  changed_at timestamptz not null default now(),
  -- Removed from the bank. Kept so other devices hear about it.
  deleted_at timestamptz,
  primary key (owner_id, bank_id, printing_key)
);
create index card_bank_cards_changed on public.card_bank_cards (owner_id, changed_at);

alter table public.card_bank_cards enable row level security;
revoke all on public.card_bank_cards from public, anon, authenticated;
grant all on public.card_bank_cards to service_role;
create policy "Owners see their card banks" on public.card_bank_cards
  for select using (owner_id = auth.uid());

-- True when the caller has a live binder or page with this id.
create function public.owns_card_bank(bank uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.binders b
                 where b.id = bank and b.owner_id = auth.uid() and b.deleted_at is null)
      or exists (select 1 from public.pages p left join public.binders b on b.id = p.binder_id
                 where p.id = bank and p.owner_id = auth.uid() and p.deleted_at is null and b.deleted_at is null)
$$;
revoke all on function public.owns_card_bank(uuid) from public, anon, authenticated;

-- Uploads changes to one bank:
--   {"bankId", "cards": [{"key", "card", "position", "owned", "knewOwned", "editedAt", "removed"}]}
-- For each card the later change wins, with one exception: an owned card is
-- never dropped or marked wanted by a device that didn't know it was owned.
-- Returns 'saved', 'gone' (no such binder or page any more) or 'full'.
create function public.sync_card_bank(payload jsonb) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := auth.uid();
  bank uuid := (payload ->> 'bankId')::uuid;
  item jsonb;
  old public.card_bank_cards;
  new_owned boolean;
  new_knew boolean;
  removed boolean;
  edited timestamptz;
  takes boolean;
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = 'P0001';
  end if;
  if not public.owns_card_bank(bank) then return 'gone'; end if;
  if jsonb_array_length(payload -> 'cards') > 5000 then return 'full'; end if;
  -- One upload to a bank at a time, so two devices can't miss each other.
  perform pg_advisory_xact_lock(hashtextextended(bank::text, 0));
  -- Far more than the app's limit; only stops runaway use.
  if (select count(*) from public.card_bank_cards c where c.owner_id = me and c.bank_id = bank and c.deleted_at is null)
     + (select count(*) from jsonb_array_elements(payload -> 'cards') i
        where not coalesce((i ->> 'removed')::boolean, false)
          and not exists (select 1 from public.card_bank_cards c where c.owner_id = me and c.bank_id = bank
                          and c.printing_key = i ->> 'key' and c.deleted_at is null)) > 2000 then
    return 'full';
  end if;

  for item in select * from jsonb_array_elements(payload -> 'cards') loop
    removed := coalesce((item ->> 'removed')::boolean, false);
    new_owned := not removed and coalesce((item ->> 'owned')::boolean, false);
    new_knew := new_owned or coalesce((item ->> 'knewOwned')::boolean, false);
    -- A device with its clock ahead can't win forever.
    edited := least((item ->> 'editedAt')::timestamptz, clock_timestamp());

    select * into old from public.card_bank_cards c
      where c.owner_id = me and c.bank_id = bank and c.printing_key = item ->> 'key';
    if not found then
      takes := true;
    elsif old.owned and not new_knew then
      takes := false;
    elsif new_owned and not old.knew_owned then
      takes := true;
    elsif edited = old.edited_at then
      takes := new_owned or not old.owned;
    else
      takes := edited > old.edited_at;
    end if;

    if takes then
      insert into public.card_bank_cards as c
        (owner_id, bank_id, printing_key, card, position, owned, knew_owned, edited_at, changed_at, deleted_at)
      values (me, bank, item ->> 'key', coalesce(item -> 'card', '{}'::jsonb), coalesce((item ->> 'position')::integer, 0),
              new_owned, new_knew, edited, clock_timestamp(), case when removed then clock_timestamp() end)
      on conflict (owner_id, bank_id, printing_key) do update set
        card = case when removed then '{}'::jsonb else excluded.card end,
        position = excluded.position, owned = excluded.owned,
        knew_owned = excluded.knew_owned, edited_at = excluded.edited_at, changed_at = excluded.changed_at,
        deleted_at = excluded.deleted_at;
    else
      -- What's kept here is news to the device that sent this, so it goes out again.
      update public.card_bank_cards c set changed_at = clock_timestamp()
        where c.owner_id = me and c.bank_id = bank and c.printing_key = item ->> 'key';
    end if;
  end loop;
  return 'saved';
end;
$$;

-- The caller's bank cards that changed since `since`, or all of them.
-- Five minutes of overlap covers uploads that were still finishing.
create function public.my_card_banks(since timestamptz default null) returns jsonb
language sql stable security definer set search_path = ''
as $$
  with banks as materialized (
    select ids.bank_id from (
      select distinct c.bank_id from public.card_bank_cards c
      where c.owner_id = auth.uid() and (since is null or c.changed_at > since - interval '5 minutes')
    ) ids where public.owns_card_bank(ids.bank_id)
  )
  select jsonb_build_object(
    'serverTime', now(),
    'cards', coalesce(jsonb_agg(jsonb_build_object(
      'bankId', c.bank_id, 'key', c.printing_key, 'position', c.position, 'owned', c.owned,
      'removed', c.deleted_at is not null,
      'card', case when c.deleted_at is null then c.card end
    ) order by c.bank_id, c.position, c.printing_key), '[]'::jsonb)
  )
  from public.card_bank_cards c join banks using (bank_id)
  where c.owner_id = auth.uid() and (since is null or c.changed_at > since - interval '5 minutes')
$$;

revoke all on function public.sync_card_bank(jsonb), public.my_card_banks(timestamptz) from public, anon;
grant execute on function public.sync_card_bank(jsonb), public.my_card_banks(timestamptz) to authenticated;
