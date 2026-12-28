-- Promos no import lists, and the English Trading Card Game Classic set.
-- Chris approved adding them on 2026-12-28.
--
-- 457 promos (86 English, 371 Japanese) that CardCorpus lists and MyBinder
-- lacked under any set name: trophy cards, event and store promos. Each was
-- compared with MyBinder's cards by name, number and picture first; cards that
-- could be one MyBinder already has were left out (Docs/decisions.md).
-- Their ids start with cardcorpus-. No import knows them, so no import touches
-- them. If TCGdex or TCGplayer lists one later, delete the row here in favor
-- of the import's once no page uses it.
--
-- Classic is TCGplayer group 23323: loaded here once, then kept fresh by the
-- nightly extras job (ENGLISH_EXTRA_GROUPS), like the other English sets
-- TCGdex doesn't have.
--
-- To undo (pages keep their own copy of a card):
--   delete from public.cards where tcgdex_id like 'cardcorpus-%';
--   delete from public.card_facts where tcgdex_id like 'cardcorpus-%';
--   update public.card_sets set total_cards = total_cards - n for the sets below;
--   drop trigger card_sets_count_added on public.card_sets;
--   delete the cards and the set 'tcgplayer-23323', and its ENGLISH_EXTRA_GROUPS line;
--   restore borrow_printing_images and refresh_set_coverage from 20261220000000 and earlier.

-- 1. Added cards next to imported ones ---------------------------------------

create function public.added_card_count(target_set uuid)
returns integer
language sql
stable
set search_path = ''
as $$
  select count(*)::integer from public.cards where set_id = target_set and tcgdex_id like 'cardcorpus-%'
$$;
revoke all on function public.added_card_count(uuid) from public, anon, authenticated;
grant execute on function public.added_card_count(uuid) to service_role;

-- An import writes how many cards its source lists; the set has the added ones too.
create function public.count_added_cards()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.total_cards := new.total_cards + public.added_card_count(new.id);
  return new;
end;
$$;
revoke all on function public.count_added_cards() from public, anon, authenticated;
create trigger card_sets_count_added
  before update of total_cards on public.card_sets
  for each row execute function public.count_added_cards();

create or replace function public.borrow_printing_images(target_set uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  filled integer;
begin
  with donors as (
    select distinct on (k.id) k.id as card_id, d.id as donor_id, d.image_base, d.image_source
    from public.cards k
    join public.cards d
      on d.set_id = k.set_id and d.id <> k.id
     and d.image_base is not null and d.borrowed_from_card_id is null
     -- Only the plain printing lends its picture, as the TCGplayer payload does:
     -- a plain card never shows a Master Ball Pattern photo.
     and d.variant = 'normal'
     -- Added promos share a name but not a picture (No. 1 Trainer of each year).
     and k.tcgdex_id not like 'cardcorpus-%' and d.tcgdex_id not like 'cardcorpus-%'
     and public.card_name_key(d.name) = public.card_name_key(k.name)
     and ((k.number <> '' and public.card_number_key(d.number) = public.card_number_key(k.number))
          or (k.number = '' and d.number = ''))
    where k.set_id = target_set and k.image_base is null
    order by k.id, d.tcgdex_id
  ), written as (
    update public.cards k
    set image_base = d.image_base, image_source = d.image_source, borrowed_from_card_id = d.donor_id, updated_at = now()
    from donors d
    where k.id = d.card_id
    returning 1
  )
  select count(*) into filled from written;
  return filled;
end;
$$;

create or replace function public.refresh_set_coverage(target_set uuid, listed integer default null, total integer default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.mark_duplicate_cards(target_set);
  perform public.borrow_printing_images(target_set);
  insert into public.set_coverage as v (set_id, language, source, our_cards, upstream_listed, upstream_total, missing_image, missing_link, checked_at)
  select s.id, s.language,
         case when s.provider_ids ? 'tcgdex' then 'tcgdex' else 'tcgplayer' end,
         count(c.id),
         listed,
         coalesce(total, case when s.provider_ids ? 'tcgdex' then s.total_cards - public.added_card_count(s.id) end),
         count(c.id) filter (where c.image_base is null),
         count(c.id) filter (where coalesce(c.provider_ids->>'tcgplayer', '') = ''),
         now()
  from public.card_sets s
  -- Added cards aren't in the source, so counting them would hide a missing one.
  left join public.cards c on c.set_id = s.id and c.tcgdex_id not like 'cardcorpus-%'
  where s.id = target_set
  group by s.id
  on conflict (set_id) do update set
    our_cards = excluded.our_cards,
    upstream_listed = coalesce(listed, v.upstream_listed),
    upstream_total = coalesce(excluded.upstream_total, v.upstream_total),
    missing_image = excluded.missing_image,
    missing_link = excluded.missing_link,
    checked_at = now();
end;
$$;

-- 2. The promos --------------------------------------------------------------

create temp table added_promos (
  language text, set_id text, tcgdex_id text, position integer, number text,
  name text, artist text, name_ja text, picture text
);
insert into added_promos values
  ('en', 'basep', 'cardcorpus-wizards-black-star-promos-56', 1, '', 'Meowth (Gold Bordered)', 'Mitsuhiro Arita', null, 'd36fd685daebe1440224469f276dbbe0'),
  ('en', 'mep', 'cardcorpus-me-black-star-promos-131', 2, '131', 'Pokémon RUN Pikachu', 'The Pokémon Company', null, '023fde05f385b3335e4d1d34095da8b1'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-tpci01-ishihara-gx', 3, 'TPCi01', 'Ishihara GX', 'Mike Cressy', null, '71c60b462daed7da20b257a1ede732ae'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-47ea3a', 4, '', 'No. 1 Trainer (2004 World Championships)', 'Nakaoka', null, '898d4121bd477958f8539130d2647044'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-350f96', 5, '', 'No. 2 Trainer (2004 World Championships)', 'K. Hoshiba', null, 'b0f70393f5efe34dc5f415264d503e1b'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-3b5693', 6, '', 'No. 3 Trainer (2004 World Championships)', 'K Hoshiba', null, '6fbf34dcb00c066ae76cbec1c9ed8c34'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-234259', 7, '', 'No. 1 Trainer (2005 World Championships)', 'Nakaoka', null, 'da8ddf6f41f2019a667521ff278aff5a'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-79d2d7', 8, '', 'No. 2 Trainer (2005 World Championships)', 'K. Hoshiba', null, 'b23e8a538f0f54e04efad4a939432bbb'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-ec8fb1', 9, '', 'No. 3 Trainer (2005 World Championships)', 'K. Hoshiba', null, 'e5b4d73da7509feae92daaf5b5ca87e7'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-6c1b24', 10, '', 'No. 1 Trainer (2006 World Championships)', 'Nakaoka', null, '7adb55b7aef96f3c4bce77654f649a5a'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-6e8e1b', 11, '', 'No. 2 Trainer (2006 World Championships)', 'K. Hoshiba', null, 'b976159e8bc08b1fede4ac7825eb78d4'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-e24a7c', 12, '', 'No. 3 Trainer (2006 World Championships)', 'K. Hoshiba', null, 'f42ccdfb7977fc5e6aeece5faa73f945'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-victory-medal-faf17c', 13, '', 'Victory Medal (Battle Road Spring 2006-2007)', 'Takumi Akabane', null, '6dbac15ba2bf2056962c8b1a83b83cc1'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-6a94e9', 14, '', 'No. 1 Trainer (2007 World Championships)', 'Nakaoka', null, '9eeb5315efaaec0782199250b53b0829'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-17fe10', 15, '', 'No. 2 Trainer (2007 World Championships)', 'K. Hoshiba', null, 'd1e11b405fa78a3afce0ef9c37d8ff06'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-68d994', 16, '', 'No. 3 Trainer (2007 World Championships)', 'K. Hoshiba', null, 'b4d4aa669b5caaf9732c58889256eba4'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-victory-medal', 17, '', 'Victory Medal (Battle Road Autumn 2007-2008)', 'Takumi Akabane', null, '5f366acca4a75cb9f4fc1fe456e211e1'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-victory-medal-b42c5c', 18, '', 'Victory Medal (Battle Road Spring 2007-2008)', 'Takumi Akabane', null, 'b5317b93667843b83a9e35ece384af43'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-7038e4', 19, '', 'No. 1 Trainer (2008 World Championships)', 'Nakaoka', null, '0665e4e89cb0f0fd3405940e6218dd70'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-94a4cc', 20, '', 'No. 2 Trainer (2008 World Championships)', 'K. Hoshiba', null, '743da825646124fe0d866480437c4cc6'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-2d33ee', 21, '', 'No. 3 Trainer (2008 World Championships)', 'K. Hoshiba', null, '91dd4865b7304a9e2de97c803fbaeb8e'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-victory-medal-8a3790', 22, '', 'Victory Medal (Battle Road Autumn 2008-2009)', 'Takumi Akabane', null, '233594822420e0208d3b53ba0ad10c36'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-victory-medal-a05295', 23, '', 'Victory Medal (Battle Road Spring 2008-2009)', 'Takumi Akabane', null, '0124d735bdb6f92cabdaa51ff15f6a3a'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-0e945f', 24, '', 'No. 1 Trainer (2009 World Championships)', 'Nakaoka', null, '4aebe12079b93485ed4f15459011a760'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-4c4e30', 25, '', 'No. 2 Trainer (2009 World Championships)', 'K. Hoshiba', null, '7d172d2dbad155384eabfdcbe761834a'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-fea41e', 26, '', 'No. 3 Trainer (2009 World Championships)', 'K. Hoshiba', null, '9cb869bd6a22b44a8e453287e6bd8776'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-victory-medal-6969cb', 27, '', 'Victory Medal (Battle Road Autumn 2009-2010)', 'Takumi Akabane', null, '9b089e85c3976029941d7ca17ef92e1d'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-victory-medal-401c9e', 28, '', 'Victory Medal (Battle Road Spring 2009-2010)', 'Takumi Akabane', null, '56f51d9880eb49d9836ed786218038eb'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-dc903a', 29, '', 'No. 1 Trainer (2010 World Championships)', 'Nakaoka', null, 'd938c94ef31f2b73509e41af20a63937'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-d52826', 30, '', 'No. 2 Trainer (2010 World Championships)', 'K. Hoshiba', null, '607bf8dd97c2f6aeb825f6c29613f002'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-94efad', 31, '', 'No. 3 Trainer (2010 World Championships)', 'Ryo Ueda', null, 'a00eb7f0533f99ae4fc1c68b8dcd64bb'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-victory-medal-59cb92', 32, '', 'Victory Medal (Battle Road Autumn 2010-2011)', 'Takashi Yamaguchi', null, '2376fabf267e55fbf26ef54b76815e9e'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-victory-medal-780408', 33, '', 'Victory Medal (Battle Road Spring 2010-2011)', 'Takashi Yamaguchi', null, '2d778c7ae15fb284675a06d0a912e29a'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-fcc370', 34, '', 'No. 1 Trainer (2011 World Championships)', 'Nakaoka', null, 'c6305702b7fc11ec3a19f00e3588c6db'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-4d365a', 35, '', 'No. 2 Trainer (2011 World Championships)', 'K. Hoshiba', null, 'a8525783156974152c99fe060cf9ac42'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-235224', 36, '', 'No. 3 Trainer (2011 World Championships)', 'K. Hoshiba', null, 'f75f3b605334454c67bd3ea63b9e22e2'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-aafddc', 37, '', 'No. 1 Trainer (2012 World Championships)', 'Nakaoka', null, 'cc8e65585a023dfc30140d5e35b2e5dd'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-69998e', 38, '', 'No. 2 Trainer (2012 World Championships)', 'K. Hoshiba', null, '09977021891f43496a98dbdfaa846315'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer', 39, '', 'No. 3 Trainer (2012 World Championships)', 'K. Hoshiba', null, '3d9fae0286201ea1f1a768154890017d'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-5e2d84', 40, '', 'No. 1 Trainer (2013 World Championships)', 'Nakaoka', null, '9a420b19d821b20234f1587bf060fd47'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-303df3', 41, '', 'No. 2 Trainer (2013 World Championships)', 'K. Hoshiba', null, '2cdcc1155e3d928c32c0d9851c8603a0'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-2dc13b', 42, '', 'No. 3 Trainer (2013 World Championships)', 'K. Hoshiba', null, '8d170df7f89f81f4c1a7a01b890ff7ed'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-8076d6', 43, '', 'No. 4 Trainer (2013 World Championships)', 'K. Hoshiba', null, '43bda225db2b9088a5f887b61cdcbfc0'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-6d8587', 44, '', 'No. 1 Trainer (2014 World Championships)', '5ban Graphics', null, '1cc5c684ae3b5cad577668030d5f7873'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-7743df', 45, '', 'No. 2 Trainer (2014 World Championships)', '5ban Graphics', null, 'd3fb59119ab3ca3915baf0cdde9baf17'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-91d39e', 46, '', 'No. 3 Trainer (2014 World Championships)', '5ban Graphics', null, '1cad4775ec6da99146797dd918fc635d'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-ad1c1d', 47, '', 'No. 4 Trainer (2014 World Championships)', '5ban Graphics', null, '245da767e812de0de1271931006f89a9'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-58e283', 48, '', 'No. 1 Trainer (2015 World Championships)', '5ban Graphics', null, '3aeb91e59062272f73f3c8899db8f29c'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-aba18a', 49, '', 'No. 2 Trainer (2015 World Championships)', '5ban Graphics', null, '9e9a4d8184a4aa41738b8917c0b577f9'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-cba87e', 50, '', 'No. 3 Trainer (2015 World Championships)', '5ban Graphics', null, 'e4cca4135c3d867ad31b79d3871d5bdc'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-9c9ba9', 51, '', 'No. 4 Trainer (2015 World Championships)', '5ban Graphics', null, '20031872a015e38d7949694cd2a80215'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-f814a6', 52, '', 'No. 1 Trainer (2016 World Championships)', '5ban Graphics', null, '982ff6f104710e1445441797f3fdbd54'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-6c91d3', 53, '', 'No. 2 Trainer (2016 World Championships)', '5ban Graphics', null, 'd35e9df263e88be1b22f1b8754c9f4b8'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-177ba9', 54, '', 'No. 3 Trainer (2016 World Championships)', '5ban Graphics', null, 'a23aa1583d6726c2613912cedf46f358'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-c4d2a6', 55, '', 'No. 4 Trainer (2016 World Championships)', '5ban Graphics', null, '023e02d782469aef38c788d092478e62'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-3f48b3', 56, '', 'No. 1 Trainer (2017 World Championships)', '5ban Graphics', null, '9157e2412cdd6b4bdae8357f696ab53c'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-619240', 57, '', 'No. 2 Trainer (2017 World Championships)', '5ban Graphics', null, '1108e9f35cdd5362b034fd04df480903'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-7d55b5', 58, '', 'No. 3 Trainer (2017 World Championships)', '5ban Graphics', null, '99fd5143de3b0e9e8a8b93978a1c7241'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-7cf2c3', 59, '', 'No. 4 Trainer (2017 World Championships)', '5ban Graphics', null, 'bfb637d36ce3056a2a90c21b08a3a9d8'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-9ac9e1', 60, '', 'No. 1 Trainer (2018 World Championships)', '5ban Graphics', null, '9a567f986fd572d4e158f0736a7985be'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-be05b2', 61, '', 'No. 2 Trainer (2018 World Championships)', '5ban Graphics', null, '371d5fa0c412dc68e4f9da2b701ac8d7'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-fe069b', 62, '', 'No. 3 Trainer (2018 World Championships)', '5ban Graphics', null, 'ff9d5fe7beef67519ce0a7a584dcf12f'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-c3e4c9', 63, '', 'No. 4 Trainer (2018 World Championships)', '5ban Graphics', null, '1265f6b7c3bdc9c3e46d8893a872f581'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-497e05', 64, '', 'No. 1 Trainer (2019 World Championships)', '5ban Graphics', null, '60d6a9abe77dfab497b38ec227bbd714'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-8689ca', 65, '', 'No. 2 Trainer (2019 World Championships)', '5ban Graphics', null, '346d3d41ae10aa71dad7043220b6541e'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-fe0852', 66, '', 'No. 3 Trainer (2019 World Championships)', '5ban Graphics', null, 'bc283d94cbb541c344dbea960918807f'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-97fac7', 67, '', 'No. 4 Trainer (2019 World Championships)', '5ban Graphics', null, '2bd6a64e3ae4adfe9593a0e3e80dc12f'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-c4bc96', 68, '', 'No. 1 Trainer (2022 World Championships)', '5ban Graphics', null, '8e500cbe7ad64640833b679e68aa91a1'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-7c343a', 69, '', 'No. 2 Trainer (2022 World Championships)', '5ban Graphics', null, null),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-bc02d9', 70, '', 'No. 3 Trainer (2022 World Championships)', '5ban Graphics', null, null),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-508548', 71, '', 'No. 4 Trainer (2022 World Championships)', '5ban Graphics', null, null),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer', 72, '', 'No. 1 Trainer (2023 World Championships)', '5ban Graphics', null, '8ab2bc8e16dfc4b22eea1fb050184fd8'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-542e37', 73, '', 'No. 2 Trainer (2023 World Championships)', '5ban Graphics', null, '134db6b723db69b10f48b4afbe6c7065'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-ca4cad', 74, '', 'No. 3 Trainer (2023 World Championships)', '5ban Graphics', null, '42145aa3638148a0efd3f7184026bbec'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer', 75, '', 'No. 4 Trainer (2023 World Championships)', '5ban Graphics', null, '4a4084d9105fd4ed65112f4ac6a43657'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-d81233', 76, '', 'No. 1 Trainer (2024 World Championships)', '5ban Graphics', null, 'd8c1ba5fd660470c5d1bae67ade52fec'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer', 77, '', 'No. 2 Trainer (2024 World Championships)', '5ban Graphics', null, '86995b1d3bee2bd7f04bdcbbcd78c7a7'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-70e7a5', 78, '', 'No. 3 Trainer (2024 World Championships)', '5ban Graphics', null, '9d55171143d41deda37746f468d86e9c'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-b4e4f9', 79, '', 'No. 4 Trainer (2024 World Championships)', '5ban Graphics', null, 'f3f6aba06d5883c01f2c033ebd174341'),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-1-trainer-e12a6c', 80, '', 'No. 1 Trainer (2025 World Championships)', '5ban Graphics', null, null),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-2-trainer-b18be4', 81, '', 'No. 2 Trainer (2025 World Championships)', '5ban Graphics', null, null),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-3-trainer-fb4963', 82, '', 'No. 3 Trainer (2025 World Championships)', '5ban Graphics', null, null),
  ('en', 'miscp', 'cardcorpus-miscellaneous-promos-no-4-trainer-c40c00', 83, '', 'No. 4 Trainer (2025 World Championships)', '5ban Graphics', null, null),
  ('en', 'smp', 'cardcorpus-sm-black-star-promos-sm103a', 84, 'SM103a', 'Lunala GX', 'PLANETA Igarashi', null, 'a069caf9201e0b8bd8011b52fbd824a3'),
  ('en', 'smp', 'cardcorpus-sm-black-star-promos-sm104a', 85, 'SM104a', 'Solgaleo GX', 'PLANETA Igarashi', null, '880697b353dfdc628ac8e8392cfaa8a8'),
  ('en', 'smp', 'cardcorpus-sm-black-star-promos-sm30a', 86, 'SM30a', 'Tapu Koko', 'kirisAki', null, '5875c29348d2c93c3f8b3ff8d2c0e5f4'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-142', 87, '142', 'Double Dragon Energy (Extra Battle Day 2024)', '5ban Graphics', 'ダブルドラゴンエネルギー', '2a811f628f426f6ea627ff9dd52f9a9a'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-144', 88, '144', 'Grabber (Event Organizer Trainer''s Pack 2024)', 'inose yukie', 'スナッチアーム', '1f3f0bcf7859ba63a73b3c55d5c9ebf9'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-145', 89, '145', 'Bravery Charm (Event Organizer Trainer''s Pack 2024)', 'Toyste Beach', '勇気のおまもり', 'ff4adfcb7f6ea940ad671be606498dc7'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-146', 90, '146', 'Technical Machine: Evolution (Event Organizer Trainer''s Pack 2024)', 'Studio Bora Inc.', 'ワザマシン エヴォリューション', '5e3da9e6e2339cfd64cc67811ef53dd2'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-172', 91, '172', 'Kangaskhan (CoroCoro Ichiban!)', 'Uta', 'ガルーラ', '712841bae15db3b4db9453a3239c5d27'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-175', 92, '175', 'Basic Grass Energy (Friend Battle Together 2024)', null, '基本草エネルギー', '33099de70e4060eb3e37bc9e9c76588e'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-176', 93, '176', 'Basic Fire Energy (Friend Battle Together 2024)', null, '基本炎エネルギー', '46f96e07176b6244885b5e21b40b09b4'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-177', 94, '177', 'Basic Water Energy (Friend Battle Together 2024)', null, '基本水エネルギー', '35c0a6918be785f722fd0fdeab95a868'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-178', 95, '178', 'Basic Lightning Energy (Friend Battle Together 2024)', null, '基本雷エネルギー', '61911968e31a902a613895130998e8ed'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-179', 96, '179', 'Basic Psychic Energy (Friend Battle Together 2024)', null, '基本超エネルギー', '84d59477656233bb8572beec1d5f6ea3'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-180', 97, '180', 'Basic Fighting Energy (Friend Battle Together 2024)', null, '基本闘エネルギー', '29fe055a6e9c2adcfd8bf4cc65a62779'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-181', 98, '181', 'Basic Darkness Energy (Friend Battle Together 2024)', null, '基本悪エネルギー', 'b3da40ea49b76b6b3fc3e14cfdb9432e'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-182', 99, '182', 'Basic Metal Energy (Friend Battle Together 2024)', null, '基本鋼エネルギー', 'a679a89096de40dd0671532172a0587b'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-220', 100, '220', 'Girafarig (Extra Battle Day 2025)', 'Ayaka Yoshida', 'キリンリキ', '8f2d622087078744c451d9e59e0dbc81'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-221', 101, '221', 'Garbodor (Extra Battle Day 2025)', 'kawayoo', 'ダストダス', '6eccbf2b0348d81ad8d140799ecfc843'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-223', 102, '223', 'Trainers'' Mail (Extra Battle Day 2025)', 'Toyste Beach', 'トレーナーズポスト', '929dec52f921776f1b815f290f088781'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-224', 103, '224', 'Computer Search (Extra Battle Day 2025)', 'Ryo Ueda', 'パソコン通信', '9ed11008e8a737f122afc2400ac59bdc'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-225', 104, '225', 'Battle Compressor (Extra Battle Day 2025)', 'Toyste Beach', 'バトルコンプレッサー', '843e9f0b962cc01f82ec2c13916b6e3c'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-226', 105, '226', 'VS Seeker (Extra Battle Day 2025)', '5ban Graphics', 'バトルサーチャー', 'd3db9ee9fb0c9a2ee9cf2cd572b2c6b7'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-228', 106, '228', 'Muscle Band (Extra Battle Day 2025)', '5ban Graphics', 'ちからのハチマキ', '2be602366cd695a87d2b30a0fbfdde24'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-229', 107, '229', 'Pokemon Ranger (Extra Battle Day 2025)', 'Yusuke Ohmura', 'ポケモンレンジャー', '6e60df4600214088d262dc6d50c743d1'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-230', 108, '230', 'Silent Lab (Extra Battle Day 2025)', 'Ryo Ueda', 'サイレントラボ', '7d8a4747fed0c2798113c3076bba4365'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-231', 109, '231', 'Double Dragon Energy (Extra Battle Day 2025)', '5ban Graphics', 'ダブルドラゴンエネルギー', '9e115f4ec555fb27f308354b18f7b9cc'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-233', 110, '233', 'Hop''s Pincurchin ex (Pokemon Card Gym 2025)', '5ban Graphics', 'ホップのバチンウニex', 'b32e6e211aecea388abfe82cb8f6f936'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-234', 111, '234', 'Drifloon (Pokemon Card Gym 2025)', 'Shimaris Yukichi', 'フワンテ', '11d29357c9970c458ad3b8e4081cc719'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-235', 112, '235', 'Drifblim (Pokemon Card Gym 2025)', 'Shimaris Yukichi', 'フワライド', '8070a05a9a7bd933707f225f5e7af17c'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-236', 113, '236', 'Tatsugiri (Pokemon Card Gym 2025)', 'Jerky', 'シャリタツ', '8e7ed825bd546f798535061a4f7d5216'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-237', 114, '237', 'Buddy-Buddy Poffin (Pokemon Card Gym 2025)', 'AYUMI ODASHIMA', 'なかよしポフィン', '23c1cc3ab26e63022e4c4d0562abd434'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-238', 115, '238', 'Arven (Pokemon Card Gym 2025)', 'GIDORA', 'ペパー', 'ba2f27cf753a74d77f4b400b9d1df321'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-240', 116, '240', 'Drayton (Pokemon Card Gym New Release Battle 2025)', 'GIDORA', 'カキツバタ', 'f49d030dee2b346d35f274c959e66e3f'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-244', 117, '244', 'Buddy-Buddy Poffin (Event Organizer Trainer''s Pack 2025)', 'AYUMI ODASHIMA', 'なかよしポフィン', '3d4577221d435e61aca13f8e1f178d1c'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-245', 118, '245', 'Ultra Ball (Event Organizer Trainer''s Pack 2025)', 'Ayaka Yoshida', 'ハイパーボール', 'c71c7be344b23ab246e235ab3bf5ecfd'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-246', 119, '246', 'Rare Candy (Event Organizer Trainer''s Pack 2025)', 'Studio Bora Inc.', 'ふしぎなアメ', 'e760857095db15ee0dd4bcff899c08de'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-247', 120, '247', 'Pokegear 3.0 (Event Organizer Trainer''s Pack 2025)', 'Toyste Beach', 'ポケギア3.0', 'd998ef3d148b30b82286bfcb5f256e52'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-248', 121, '248', 'Switch (Event Organizer Trainer''s Pack 2025)', 'Studio Bora Inc.', 'ポケモンいれかえ', '302933b4688d861f6768ae83b5e52eb2'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-249', 122, '249', 'Black Belt''s Training (Event Organizer Trainer''s Pack 2025)', 'GOSSAN', 'からておうの稽古', '287896cdc63be8f1a3304d79b9f0a9f9'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-251', 123, '251', 'Lively Stadium (Event Organizer Trainer''s Pack 2025)', 'imoniii', 'エキサイトスタジアム', 'ccda7336750869347e2c6d7c2b4f307a'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-252', 124, '252', 'Nemona (Hot Wind Arena Sealed Battle)', 'Sanosuke Sakuma', 'ネモ', '2d75d89e17d4203f25d65845520e45c5'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-253', 125, '253', 'Nemona (Hot Wind Arena Sealed Battle)', 'Sanosuke Sakuma', 'ネモ', '3c7c37d6de2e5c9bc5f50b4b32d1f802'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-254', 126, '254', 'Ethan''s Ho-Oh ex (Hot Wind Arena Sealed Battle)', 'aky CG Works', 'ヒビキのホウオウex', 'e78ad753ba4cb70fa3126432b31a829a'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-256', 127, '256', 'Arven''s Mabosstiff ex (Hot Wind Arena Sealed Battle)', 'akagi', 'ペパーのマフィティフex', 'c5f5e66a4ce13dba49ebbcd308b882ba'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-257', 128, '257', 'Iono''s Tadbulb (CoroCoro Ichiban!)', 'kurumitsu', 'ナンジャモのズピカ', '1d47467a959eb605a1b2cd5ddf3cb0d1'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-266', 129, '266', 'Night Stretcher (Pokemon Card Gym 2025)', 'Toyste Beach', '夜のタンカ', 'ae1c09a284599b7df9a80105e60efa91'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-267', 130, '267', 'Team Rocket''s Hypnotizer (Pokemon Card Gym 2025)', 'Toyste Beach', 'ロケット団のさいみん装置', 'df8c35150dd7c99bf938ff880b8c7b14'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-268', 131, '268', 'Kieran (Pokemon Card Gym 2025)', 'GIDORA', 'スグリ', '1b2b4a7ea97d5b74fb779a3dc343efa0'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-269', 132, '269', 'Iris''s Fighting Spirit (Pokemon Card Gym New Release Battle 2025)', 'yuu', 'アイリスの闘志', '589465a2a4d7bd3859306184d331d9b4'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-272', 133, '272', 'Energy Search (Victini BWR Competition 2025)', 'Toyste Beach', 'エネルギー転送', '9623e92f3d34f1936c083a482508693d'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-273', 134, '273', 'Potion (Victini BWR Competition)', 'Ayaka Yoshida', 'きずぐすり', '280460bb35fa675145efc69a5b44bbf0'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-274', 135, '274', 'Crushing Hammer (Victini BWR Competition)', 'Ayaka Yoshida', 'クラッシュハンマー', '74694629421894540dbadba26f7ea031'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-275', 136, '275', 'Ultra Ball (Victini BWR Competition)', 'Ayaka Yoshida', 'ハイパーボール', '868ad1d2f15842d296852dcd8255be8c'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-276', 137, '276', 'Switch (Victini BWR Competition)', 'Studio Bora Inc.', 'ポケモンいれかえ', '1632644ce7e56176055539ae4d868579'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-277', 138, '277', 'Pokemon Catcher (Victini BWR Competition)', 'Studio Bora Inc.', 'ポケモンキャッチャー', '4274e033afd2aa6f30e7a59f2e9cb048'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-278', 139, '278', 'Boss''s Orders (Victini BWR Competition)', 'NC Empire', 'ボスの指令', 'b8fca73537e9aa6648eac6393cd6b582'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-280', 140, '280', 'Basic Grass Energy (Victini BWR Competition 2025)', null, '基本草エネルギー', '51fdf47fa3f3da5f54cadc8e9500b737'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-281', 141, '281', 'Basic Fire Energy (Victini BWR Competition 2025)', null, '基本炎エネルギー', '072617bc0727ead087b87c6fcd00609e'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-282', 142, '282', 'Basic Water Energy (Victini BWR Competition 2025)', null, '基本水エネルギー', '09c4ef97c27ebd4be2fa9be5586c9609'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-283', 143, '283', 'Basic Lightning Energy (Victini BWR Competition 2025)', null, '基本雷エネルギー', '33563b319c6880c5dd933725e43fe57f'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-284', 144, '284', 'Basic Psychic Energy (Victini BWR Competition 2025)', null, '基本超エネルギー', '04dff0d7cd1cbb54aa28a106b0f50a9e'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-285', 145, '285', 'Basic Fighting Energy (Victini BWR Competition 2025)', null, '基本闘エネルギー', 'd40deab7e9e05b8cfd40938aa16654b0'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-286', 146, '286', 'Basic Darkness Energy (Victini BWR Competition 2025)', null, '基本悪エネルギー', '5b6f8368648be9188fb4ae4485a8f061'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-287', 147, '287', 'Basic Metal Energy (Victini BWR Competition 2025)', null, '基本鋼エネルギー', '3a804ba9f51b3d83b2b77717a22d3080'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-no-501', 148, '', 'Victory Symbol (Champions League 2023 Aichi) [2nd Place]', '5ban Graphics', '勝利のしるし', '4cb6aa0f29c5adb63cb6ecc6ab61d5fd'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-no-500', 149, '', 'Victory Symbol (Champions League 2023 Aichi) [3rd Place]', '5ban Graphics', '勝利のしるし', '29c1c03b0c4c05dbe927e2df1f22852f'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-no-502', 150, '', 'Victory Symbol (Champions League 2023 Aichi) [Winner]', '5ban Graphics', '勝利のしるし', '0dc32f2d5d7e14792fb9a33b825dcb54'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-no-505', 151, '', 'Victory Symbol (Champions League 2024 Aichi) [2nd Place]', '5ban Graphics', '勝利のしるし', '56657a970100bfe6f0b45de8f2a9face'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-no-504', 152, '', 'Victory Symbol (Champions League 2024 Aichi) [3rd Place]', '5ban Graphics', '勝利のしるし', 'd5efc19ebd7088ceb9c3041524a4a74c'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-no-506', 153, '', 'Victory Symbol (Champions League 2024 Aichi) [Winner]', '5ban Graphics', '勝利のしるし', '28302822a07546d0826c5c179d3017e1'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-no-507', 154, '', 'Paradise Resort (World Championships 2024)', 'Naoki Saito', 'パラダイスリゾート', 'b0ef15884d60190ff2597a57e1ac236d'),
  ('ja', 'tcgplayer-23779', 'cardcorpus-scarlet-violet-promos-no-511', 155, '', 'Paradise Resort (World Championships 2025)', 'Naoki Saito', 'パラダイスリゾート', 'e62d656b5a0a9fe49f4cf0b673d87f8e'),
  ('ja', 'tcgplayer-23876', 'cardcorpus-sword-shield-promos-no-370', 156, '', 'Victory Proof (Champions League 2023 Yokohama) [2nd Place]', '5ban Graphics', '勝利の証（2位）', '78c4f493f6f4a54ea4c7bd80137987b8'),
  ('ja', 'tcgplayer-23876', 'cardcorpus-sword-shield-promos-no-369', 157, '', 'Victory Proof (Champions League 2023 Yokohama) [3rd Place]', '5ban Graphics', '勝利の証（3位）', 'c75e744a156433c3b55bef1ad59925dc'),
  ('ja', 'tcgplayer-23876', 'cardcorpus-sword-shield-promos-no-371', 158, '', 'Victory Proof (Champions League 2023 Yokohama) [Winner]', '5ban Graphics', '勝利の証（優勝）', '9b355143b784aa7ef00b062100b7feaa'),
  ('ja', 'tcgplayer-23876', 'cardcorpus-sword-shield-promos-no-367', 159, '', 'Victory Proof (Champions League 2023 Kyoto) [2nd Place]', '5ban Graphics', '勝利の証（2位）', '44c1411beda27fccb30c280e047c6c44'),
  ('ja', 'tcgplayer-23876', 'cardcorpus-sword-shield-promos-no-366', 160, '', 'Victory Proof (Champions League 2023 Kyoto) [3rd Place]', '5ban Graphics', '勝利の証（3位）', 'afc1fea0551dc421a5378dd90b479bf0'),
  ('ja', 'tcgplayer-23876', 'cardcorpus-sword-shield-promos-no-368', 161, '', 'Victory Proof (Champions League 2023 Kyoto) [Winner]', '5ban Graphics', '勝利の証（優勝）', '1a8796a6f58d81676a39ffdf8a6b5166'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-427', 162, '', 'Basic Fire Energy (EDION Limited Stamp Campaign 2017)', null, '基本炎エネルギー', 'fd698386520a4d4eb4767b5cf6d7fc4a'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-428', 163, '', 'Basic Water Energy (EDION Limited Stamp Campaign 2017)', null, '基本水エネルギー', 'ccb6fd978b1a446f0a64065b3545ef93'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-413', 164, '', 'Victory Decoration (Champions League 2017 Osaka) [2nd Place]', '5ban Graphics', '勝利の勲章', 'ee3d75411971681b64b6521bc009f623'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-412', 165, '', 'Victory Decoration (Champions League 2017 Osaka) [3rd Place]', '5ban Graphics', '勝利の勲章', '51ab1e4b5c3a34d776034bdc09f303ee'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-414', 166, '', 'Victory Decoration (Champions League 2017 Osaka) [Winner]', '5ban Graphics', '勝利の勲章', '24e58b4c2e3a11f30d5871dbdb30d916'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-416', 167, '', 'Victory Decoration (Champions League 2017 Sendai) [2nd Place]', '5ban Graphics', '勝利の勲章', 'b5d955a7a17974fb7fb1ff0cadb19498'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-415', 168, '', 'Victory Decoration (Champions League 2017 Sendai) [3rd Place]', '5ban Graphics', '勝利の勲章', '719a03ed70557f8c1671bb43f61de6f8'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-417', 169, '', 'Victory Decoration (Champions League 2017 Sendai) [Winner]', '5ban Graphics', '勝利の勲章', 'dc15622a986e89d45afe2b73c6d8324a'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-425', 170, '', 'Victory Decoration (Champions League 2017 Chiba) [2nd Place]', '5ban Graphics', '勝利の勲章', 'c6170f89855e7f741df7564ee784bc59'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-424', 171, '', 'Victory Decoration (Champions League 2017 Chiba) [3rd Place]', '5ban Graphics', '勝利の勲章', '06dbfbf1dcb8cb6b6f66a30ee39e7dd9'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-426', 172, '', 'Victory Decoration (Champions League 2017 Chiba) [Winner]', '5ban Graphics', '勝利の勲章', 'e4ce687fb5fabe5d885fced93e22012a'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-419', 173, '', 'Victory Decoration (Champions League 2017 Aichi) [2nd Place]', '5ban Graphics', '勝利の勲章', '703c8aff76f856d3de0daa703429b476'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-418', 174, '', 'Victory Decoration (Champions League 2017 Aichi) [3rd Place]', '5ban Graphics', '勝利の勲章', '4c8cb84d762cdb455e63240c0a9b002c'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-420', 175, '', 'Victory Decoration (Champions League 2017 Aichi) [Winner]', '5ban Graphics', '勝利の勲章', '1035983667aec36a1c5680ce2e070499'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-422', 176, '', 'Victory Decoration (Champions League 2017 Okayama) [2nd Place]', '5ban Graphics', '勝利の勲章', '9ac4f05dadf3ba0f90a5a4b6f89043a1'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-421', 177, '', 'Victory Decoration (Champions League 2017 Okayama) [3rd Place]', '5ban Graphics', '勝利の勲章', '59522cf820b70e1103a8ef7eb86a5413'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-423', 178, '', 'Victory Decoration (Champions League 2017 Okayama) [Winner]', '5ban Graphics', '勝利の勲章', '9a07ed7bfdf41ae65d9545f7061bd7d5'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-429', 179, '', 'Ho-Oh GX (Ho-Oh GX Special Jumbo Card Pack)', 'PLANETA', null, '66a9ccdef1ea041d1e3687c7d6fb9679'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-430', 180, '', 'Champions Festival (World Championships 2017)', 'Naoki Saito', 'チャンピオンズフェスティバル', '0534fd904daf4289f118f53a12a47ca6'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-432', 181, '', 'Victory Decoration (Champions League 2018 Yokohama) [2nd Place]', '5ban Graphics', '勝利の勲章', '858415e0234fe05cf201a5ecb3269afa'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-431', 182, '', 'Victory Decoration (Champions League 2018 Yokohama) [3rd Place]', '5ban Graphics', '勝利の勲章', '6b6c5bbb8f24e255dd044e5d1ce2f59a'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-433', 183, '', 'Victory Decoration (Champions League 2018 Yokohama) [Winner]', '5ban Graphics', '勝利の勲章', '1dd693416c7ff3f7fe51f71590927306'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-443', 184, '', 'Palace Book (Pokemon Card Gym Palace Battle 2017)', '5ban Graphics', '殿堂の書', '81a003e08e139f4d5446623e0539aaf0'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-435', 185, '', 'Victory Decoration (Champions League 2018 1st Certified Tournament) [2nd Place]', '5ban Graphics', '勝利の勲章', '05cb66e0979770f845ccaa71df24c6eb'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-434', 186, '', 'Victory Decoration (Champions League 2018 1st Certified Tournament) [3rd Place]', '5ban Graphics', '勝利の勲章', '7c520a498474ec8db689b0b0c9ac8f99'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-436', 187, '', 'Victory Decoration (Champions League 2018 1st Certified Tournament) [Winner]', '5ban Graphics', '勝利の勲章', '48f1214aa077410744801d204c4939a9'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-445', 188, '', 'Hau (Sky-Splitting Charisma Sealed Game)', 'Ken Sugimori', 'ハウ', '56a6809860c97871ffa21c31f67b20c6'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-446', 189, '', 'Sophocles (Sky-Splitting Charisma Sealed Game)', 'Ken Sugimori', 'マーマネ', 'c8d3f15b91c8c98980de56f47c7feed2'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-444', 190, '', 'Ultra Ball (Sky-Splitting Charisma Sealed Game)', 'Ryo Ueda', 'ハイパーボール', 'dfc5dc08f5b7b85b07e0cf99bcfa09fa'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-438', 191, '', 'Victory Decoration (Champions League 2018 Nagoya) [2nd Place]', '5ban Graphics', '勝利の勲章', '369558ea5f2e5f7454f607d4c4efa3ae'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-437', 192, '', 'Victory Decoration (Champions League 2018 Nagoya) [3rd Place]', '5ban Graphics', '勝利の勲章', '9f70cb73c5f56b92a36cc3a8dc09a072'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-439', 193, '', 'Victory Decoration (Champions League 2018 Nagoya) [Winner]', '5ban Graphics', '勝利の勲章', '22353ea80a1416cad7b6d5e6890b16f6'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-448', 194, '', 'Champions Festival (World Championships 2018)', 'Naoki Saito', 'チャンピオンズフェスティバル', '837ce56dc55c13ee0d97b946f2db4412'),
  ('ja', 'tcgplayer-23881', 'cardcorpus-sun-moon-promos-no-454', 195, '', 'Mewtwo & Mew GX (Mewtwo & Mew GX Special Jumbo Card Pack)', 'Mitsuhiro Arita', null, 'a0dc782a3ee1c33a93b72690b704cd30'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-pikachu', 196, 'XY-P', 'Pikachu (POKEMON with YOU Wagon)', 'Naoki Saito', 'ピカチュウ', '7249f0fb3e7019cd850f9868e26a4a86'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-gyarados', 197, 'XY-P', 'Gyarados (Pokemon Center Hiroshima Gyarados Battle)', 'TOKIYA', 'ギャラドス', 'c5406a016892262449a3d9f835e9681e'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-psyduck', 198, 'XY-P', 'Psyduck (Junichi Masuda Signing Sessions)', 'Tomokazu Komiya', 'コダック', '3e9372868d7dfe2335fb620a4ce540e5'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-m-garchomp-ex', 199, 'XY-P', 'M Garchomp EX (Kamex Mega Battle 2016)', '5ban Graphics', 'MガブリアスEX', '1728b979b5ed271e1441c0d13fbcc020'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-mewtwo-ex', 200, 'XY-P', 'Mewtwo EX (20th Anniversary Festa)', 'Eske Yoshinob', null, '3d243f04d728052bb91cb37be2afb6e7'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-299', 201, '', 'Team Flare Grunt (Pokemon Game Show 2013 Mystery Card Battle)', 'Yusuke Ohmura', 'フレア団のしたっぱ', 'daea7168071acd104b46a3e553fa03d8'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-307', 202, '', 'Basic Darkness Energy (Lawson Pokemon Coin Set 2013)', null, null, '9cd06101372dc23d24855ae2263a8ed7'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-309', 203, '', 'Basic Fairy Energy (Lawson Pokemon Coin Set 2013)', null, null, 'b24aab88df42eefadee7be15215bf0b7'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-306', 204, '', 'Basic Fighting Energy (Lawson Pokemon Coin Set 2013)', null, null, '49f1f300e6f1368f244fbcdee8c68813'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-302', 205, '', 'Basic Fire Energy (Lawson Pokemon Coin Set 2013)', null, null, '6cdb5652a3d2bd81efc5d10cc382f699'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-301', 206, '', 'Basic Grass Energy (Lawson Pokemon Coin Set 2013)', null, null, '8d15b623a0eef49ffc397b3d8607d592'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-304', 207, '', 'Basic Lightning Energy (Lawson Pokemon Coin Set 2013)', null, null, '3ef5f9826cf067959df78517cfa1d436'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-308', 208, '', 'Basic Metal Energy (Lawson Pokemon Coin Set 2013)', null, null, 'a31d6b41e52b855eb7b5ddca70423d80'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-305', 209, '', 'Basic Psychic Energy (Lawson Pokemon Coin Set 2013)', null, null, '547e1a6e63700e407f7d1a1f510e191f'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-303', 210, '', 'Basic Water Energy (Lawson Pokemon Coin Set 2013)', null, null, '669289eb0ab4bd72317127305c0c2258'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-310', 211, '', 'Muscle Band (Battle Festa 2013)', '5ban Graphics', 'ちからのハチマキ', '2478f811fe2015b41ec1e4cc93a985ac'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-314', 212, '', 'Tierno (Battle Festa 2013)', 'Ken Sugimori', 'ティエルノ', '84b63da8fb37bf6311c02d1856b4e0d8'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-victory-ring-bronze', 213, '', 'Victory Ring (Battle Festa 2013) [Bronze]', '5ban Graphics', 'ビクトリーリング', 'b8596914d4a8fdb565c71cbe6ad9c3dd'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-victory-ring-gold', 214, '', 'Victory Ring (Battle Festa 2013) [Gold]', '5ban Graphics', 'ビクトリーリング', '774dc95e7466bd1a297cb5525d39fbd4'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-victory-ring-silver', 215, '', 'Victory Ring (Battle Festa 2013) [Silver]', '5ban Graphics', 'ビクトリーリング', '45799f77516effa9914d3ddf525a9c9c'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-317', 216, '', 'Basic Fighting Energy (Pokemon Card Gym 2014)', null, '基本闘エネルギー', 'd5e6d37cb1c0276330cbb07d714df46c'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-315', 217, '', 'Basic Lightning Energy (Pokemon Card Gym 2014)', null, '基本雷エネルギー', '01e646da82ad96616e00f6c8b59dac13'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-316', 218, '', 'Basic Psychic Energy (Pokemon Card Gym 2014)', null, '基本超エネルギー', 'fb96bfc4d37c378151152fda59767fd2'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-322', 219, '', 'Basic Darkness Energy (Pokemon Card Gym 2014)', null, '基本悪エネルギー', '14020b8c9e8447659347b238b202ad89'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-321', 220, '', 'Basic Fire Energy (Pokemon Card Gym 2014)', null, '基本炎エネルギー', '7a477fcbb7a0a85530e8d5da8a49cb2c'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-320', 221, '', 'Basic Grass Energy (Pokemon Card Gym 2014)', null, '基本草エネルギー', '8edc43f2a0d55fab8914158cdd054028'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-324', 222, '', 'Basic Fire Energy (Lizardon Mega Battle 2014)', null, '基本炎エネルギー', '049853ca8bebb5c37e025bdeab27e179'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-325', 223, '', 'Blacksmith (Lizardon Mega Battle 2014)', 'Masakazu Fukuda', '鍛冶屋', '63dd28af53bc1d57661280fa492456b9'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-326', 224, '', 'Protection Cube (Lizardon Mega Battle 2014)', 'Toyste Beach', 'プロテクトキューブ', '06f2704bdd4b6c7b58d6caf85c20b22e'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-323', 225, '', 'Greninja (Lizardon Mega Battle 2014)', 'Akira Komayama', 'ゲッコウガ', 'ce17e0976c5f7929d6f52638e73b1027'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-327', 226, '', 'Victory Ring (Lizardon Mega Battle 2014) [Bronze]', '5ban Graphics', 'ビクトリーリング', '44e7e777564db06e87cd6f3f9e2847cc'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-328', 227, '', 'Victory Ring (Lizardon Mega Battle 2014) [Gold]', '5ban Graphics', 'ビクトリーリング', 'bca513166d2645c6f6f97e939514917d'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-329', 228, '', 'Victory Ring (Lizardon Mega Battle 2014) [Silver]', '5ban Graphics', 'ビクトリーリング', '62540d9da9332eee0f5a69bcb838525f'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-330', 229, '', 'Pokemon Card Gym Medal (Gym Leader Finals 2014)', '5ban Graphics', 'ポケモンカードジムメダル', '45a620ac6dde0f6d284949bf46a85a93'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-331', 230, '', 'Champions Festival (World Championships 2014)', 'Naoki Saito', 'チャンピオンズフェスティバル', '60b7f04ae9a21295582e721e1ec30658'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-347', 231, '', 'Palace Book (Pokemon Card Gym Palace Battle 2014)', '5ban Graphics', '殿堂の書', '94feae5a6cc83438b463778f48cbd0ac'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-335', 232, '', 'Basic Fairy Energy (Pokemon Card Gym 2014)', null, '基本フェアリーエネルギー', 'd5df9aef1be67072913a6a788ea875b9'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-334', 233, '', 'Basic Metal Energy (Pokemon Card Gym 2014)', null, '基本鋼エネルギー', '12962aaeaa1c852c5b149f96f474bf6c'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-333', 234, '', 'Basic Water Energy (Pokemon Card Gym 2014)', null, '基本水エネルギー', 'e48301bb317a84298fa3b1d3bcc0c3ca'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-336', 235, '', 'Great Ball (Deck Building Seminar 2014)', 'Toyste Beach', null, '09c19ee4f2fc392128f6d940bc90cf62'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-pokemon-catcher', 236, '', 'Pokemon Catcher (Deck Building Seminar 2014)', '5ban Graphics', null, '3800660ede27341712707ab77100fce2'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-shauna', 237, '', 'Shauna (Deck Building Seminar 2014)', 'Ken Sugimori', null, 'f259a69eb916d26544eb75e1aba0dc83'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-switch', 238, '', 'Switch (Deck Building Seminar 2014)', '5ban Graphics', null, 'e30090398350b2cac08ccadcb6a20ec3'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-tierno', 239, '', 'Tierno (Deck Building Seminar 2014)', 'Ken Sugimori', null, '1b2a45747bcfbd35417797c761d65b31'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-342', 240, '', 'Absol EX (Battle Festa 2014)', 'PLANETA', 'アブソルEX', 'd3f0bca2174cf8c27bc71c7c51094b9f'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-343', 241, '', 'M Absol EX (Battle Festa 2014)', '5ban Graphics', 'MアブソルEX', '8858d76defa035d3e07172175432f416'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-341', 242, '', 'Robo Substitute (Battle Festa 2014 Victory Battle Gym MIX)', 'Toyste Beach', 'みがわりロボ（フレア団ギア）', '59456a474f0d7a2ad84e2899726bb691'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-344', 243, '', 'Victory Ring (Battle Festa 2014 Victory Battle Gym MIX) [Bronze]', '5ban Graphics', 'ビクトリーリング', '5085216f5774c56c5045a8c8d70f0c7e'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-346', 244, '', 'Victory Ring (Battle Festa 2014 Victory Battle Gym MIX) [Gold]', '5ban Graphics', 'ビクトリーリング', '3669db757c399c62fa16762d87b33ea6'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-345', 245, '', 'Victory Ring (Battle Festa 2014 Victory Battle Gym MIX) [Silver]', '5ban Graphics', 'ビクトリーリング', '3bd7c1a2e91c0712dc871e1015fa821a'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-403', 246, '', 'Basic Darkness Energy (Golden Present Campaign 2015)', null, '基本悪エネルギー', 'a027be2293940342f277a4622b81696f'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-402', 247, '', 'Basic Grass Energy (Golden Present Campaign 2015)', null, '基本草エネルギー', '53db17ca83c0184dbcfc069ce154185e'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-378', 248, '', 'Goomy (Pokemon Art Academy x Pokemon Card Game Contest)', 'Mio Muroi', 'ヌメラ', '93e7dfbb94a52689041ed64abfc08f56'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-380', 249, '', 'Gourgeist (Pokemon Art Academy x Pokemon Card Game Contest)', 'rina', 'パンプジン', 'ff7f59e4ba3624d8fa5528015b8a0221'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-381', 250, '', 'Mudkip (Pokemon Art Academy x Pokemon Card Game Contest)', 'Daisuke Ochiai', 'ミズゴロウ', '00156239104f98b403c7328941687e48'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-382', 251, '', 'Pikachu (Pokemon Art Academy x Pokemon Card Game Contest) [Ginga]', 'Ginga', 'ピカチュウ', 'c5b93d09979399ece1df5fe5b833a4a6'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-385', 252, '', 'Pikachu (Pokemon Art Academy x Pokemon Card Game Contest) [Mame Akimaru]', 'Mame Akimaru', 'ピカチュウ', 'b7a69ee0c0a528de6a2089dd8ecdd538'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-387', 253, '', 'Pikachu (Pokemon Art Academy x Pokemon Card Game Contest) [Sayaka Maruyama]', 'Sayaka Maruyama', 'ピカチュウ', '8d3736319d8b78336ee15d2535e4eb75'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-386', 254, '', 'Pikachu (Pokemon Art Academy x Pokemon Card Game Contest) [Y. Fujishima]', 'Y. Fujishima', 'ピカチュウ', '97e3044367a91f8d38b2f3fced6df020'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-383', 255, '', 'Pikachu (Pokemon Art Academy x Pokemon Card Game Contest) [gogotake]', 'gogotake', 'ピカチュウ', 'd2ae76a1ad52bef60cee06d97ae47105'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-384', 256, '', 'Pikachu (Pokemon Art Academy x Pokemon Card Game Contest) [pikamania]', 'pikamania', 'ピカチュウ', 'd899a12f032bd89d12c74a216c60464d'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-379', 257, '', 'Sableye (Pokemon Art Academy x Pokemon Card Game Contest)', 'iwaiya', 'ヤミラミ', '0b69324d30aec1030c3bc47a62d2075c'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-351', 258, '', 'Basic Fighting Energy (Pokemon Card Gym 2015)', null, '基本闘エネルギー', 'b18277bd07b0b617d9412d60e0f33c46'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-349', 259, '', 'Basic Grass Energy (Pokemon Card Gym 2015)', null, '基本草エネルギー', '47e9b5b8ac4a8afca3044086d0028e50'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-350', 260, '', 'Basic Water Energy (Pokemon Card Gym 2015)', null, '基本水エネルギー', 'e8b172b4aa421360efaed4d8e432f8a8'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-362', 261, '', 'Gym Badge (Brawly)', '5ban Graphics', 'ジムバッジ', '908d0823006a0606369b1bc586c15bb6'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-364', 262, '', 'Gym Badge (Flannery)', '5ban Graphics', 'ジムバッジ', '2033611226999de645eeddb71ce6f4cb'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-365', 263, '', 'Gym Badge (Norman)', '5ban Graphics', 'ジムバッジ', '2379a1f414b2ddd94babce7c4083b3d3'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-361', 264, '', 'Gym Badge (Roxanne)', '5ban Graphics', 'ジムバッジ', '56c538ea24073c4caefa5d705dd0e1ae'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-367', 265, '', 'Gym Badge (Tate & Liza)', '5ban Graphics', 'ジムバッジ', 'a8628dd3bece407de28362f4a0300b65'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-368', 266, '', 'Gym Badge (Wallace)', '5ban Graphics', 'ジムバッジ', 'f48764e821cb3f747d323f215ce7efbb'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-363', 267, '', 'Gym Badge (Wattson)', '5ban Graphics', 'ジムバッジ', 'a4bf918a01ffd2de1c3260d9f300799f'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-366', 268, '', 'Gym Badge (Winona)', '5ban Graphics', 'ジムバッジ', '5fe0d45950e379fbff7c1fd76ce9c6b2'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-369', 269, '', 'Basic Fire Energy (Pokemon Card Gym 2015)', null, '基本炎エネルギー', 'faa21ae3937f1a1dd237cc61a94d84c9'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-370', 270, '', 'Basic Lightning Energy (Pokemon Card Gym 2015)', null, '基本雷エネルギー', '3835295cb6cbe437a74b847da9584d42'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-371', 271, '', 'Basic Metal Energy (Pokemon Card Gym 2015)', null, '基本鋼エネルギー', '296c757371731a73d74900d36fcc8d10'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-373', 272, '', 'M Swampert EX (Rayquaza Mega Battle)', '5ban Graphics', 'MラグラージEX', '05c49c1835188efbc43bc7c5514f4202'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-374', 273, '', 'Victory Ring (Rayquaza Mega Battle) [Bronze]', '5ban Graphics', 'ビクトリーリング', '9357f8640a31f46ab56e1012e64b8d93'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-376', 274, '', 'Victory Ring (Rayquaza Mega Battle) [Gold]', '5ban Graphics', 'ビクトリーリング', '3fc3c1da028b28c43043d4c643a4ad0d'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-375', 275, '', 'Victory Ring (Rayquaza Mega Battle) [Silver]', '5ban Graphics', 'ビクトリーリング', 'fb8e9ddaae4647387a55be8747f554bc'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-388', 276, '', 'Champions Festival (World Championships 2015)', 'Naoki Saito', 'チャンピオンズフェスティバル', 'ecf275f35347ad3ecef0d425661edc88'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-390', 277, '', 'Basic Darkness Energy (Pokemon Card Gym 2015)', null, '基本悪エネルギー', '3a381801116b0c693ce31e71a05f3164'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-391', 278, '', 'Basic Fairy Energy (Pokemon Card Gym 2015)', null, '基本フェアリーエネルギー', '8d3d8a3a2483b460637a345553051811'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-389', 279, '', 'Basic Psychic Energy (Pokemon Card Gym 2015)', null, '基本超エネルギー', '497509fdbb32adeb8fcfd762a79f53d6'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-397', 280, '', 'Bronzong (Battle Festa 2015)', 'match', 'ドータクン', '8e046cb4a59a755edecc956d6ca6519c'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-double-dragon-energy', 281, '', 'Double Dragon Energy (Battle Festa 2015 CoroCoro Challenge)', '5ban Graphics', 'ダブルドラゴンエネルギー', '6a43948075822c764a14f77edda2af84'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-398', 282, '', 'Empoleon BREAK (Battle Festa 2015)', '5ban Graphics', null, '0526078064667ea61bfc48c802adc9b0'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-396', 283, '', 'Max Potion (Battle Festa 2015 Victory Battle)', 'Toyste Beach', 'まんたんのくすり', '74b78db0e7230fa983e92b2447a9ab2e'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-393', 284, '', 'Victory Ring (Battle Festa 2015 CoroCoro Challenge) [Bronze]', '5ban Graphics', 'ビクトリーリング', '97ccd6d2632282503681f4fd7de7b45f'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-395', 285, '', 'Victory Ring (Battle Festa 2015 CoroCoro Challenge) [Gold]', '5ban Graphics', 'ビクトリーリング', '9d6ed1d2bf3e221e34b8d7b40c43487a'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-394', 286, '', 'Victory Ring (Battle Festa 2015 CoroCoro Challenge) [Silver]', '5ban Graphics', 'ビクトリーリング', '418ab37e64369cb93e2c10ea1299e048'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-399', 287, '', 'Victory Ring (Battle Festa 2015 Victory Battle) [Bronze]', '5ban Graphics', 'ビクトリーリング', '37b8dc42e468a517c97453643e9291f3'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-401', 288, '', 'Victory Ring (Battle Festa 2015 Victory Battle) [Gold]', '5ban Graphics', 'ビクトリーリング', '0ab733b8426a533161e333d3f3e08eff'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-400', 289, '', 'Victory Ring (Battle Festa 2015 Victory Battle) [Silver]', '5ban Graphics', 'ビクトリーリング', 'bb46d836a7fe6619ae90f4dd8b07433e'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-406', 290, '', 'Pikachu (Collabo Mignon 2016)', 'Mizue', 'ピカチュウ', '073e9bac69cb493971ea766b601bd90e'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-xy-p-crobat-break', 291, '', 'Crobat BREAK (Crobat BREAK Battle)', '5ban Graphics', null, '98ac0a802649fe855a13b3ec7b9f4bc2'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-409', 292, '', 'Crobat BREAK (Kamex Mega Battle 2016)', '5ban Graphics', null, 'b41ad1febf3c73ffa747ff01fa3cfd83'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-407', 293, '', 'Fighting Fury Belt (Kamex Mega Battle 2016)', 'Toyste Beach', '闘魂のまわし', '4adb03ee682d1693d718a0e48cd55fbb'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-410', 294, '', 'Garchomp Spirit Link (Kamex Mega Battle 2016)', '5ban Graphics', 'ガブリアスソウルリンク', 'e8312ed9fcba2e117a9f25bb90e4a0e7'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-412', 295, '', 'Victory Ring (Kamex Mega Battle Victory Battle) [Bronze]', '5ban Graphics', 'ビクトリーリング', '3bb5fda37b1b6ca44f55d911388eb8ee'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-414', 296, '', 'Victory Ring (Kamex Mega Battle Victory Battle) [Gold]', '5ban Graphics', 'ビクトリーリング', 'c15d06189ba93ff59be945fead53b543'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-413', 297, '', 'Victory Ring (Kamex Mega Battle Victory Battle) [Silver]', '5ban Graphics', 'ビクトリーリング', '9cb7cb95f02a1c93a5984278414f985c'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-418', 298, '', 'Max Revive (Event Organizer Promotion 2016)', '5ban Graphics', 'げんきのかたまり', '61a356656d30f2900b06b84888a41229'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-420', 299, '', 'Pokemon Catcher (Event Organizer Promotion 2016)', '5ban Graphics', 'ポケモンキャッチャー', '9af59e65c4c94a352341bc5412d2b4c0'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-416', 300, '', 'Potion (Event Organizer Promotion 2016)', '5ban Graphics', 'きずぐすり', 'c527175f4f8d255df8bb965844dce51b'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-421', 301, '', 'Professor Sycamore (Event Organizer Promotion 2016)', 'Yusuke Ohmura', 'プラターヌ博士', '74a73e82e883e17a0d95d28f19de84b8'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-417', 302, '', 'Red Card (Event Organizer Promotion 2016)', '5ban Graphics', 'レッドカード', '90c25fe3cd45b9c8107299e8b7dd1597'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-422', 303, '', 'Shauna (Event Organizer Promotion 2016)', 'Ken Sugimori', 'サナ', '6663813807405a798046f03bb09a7ade'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-419', 304, '', 'Switch (Event Organizer Promotion 2016)', '5ban Graphics', 'ポケモンいれかえ', 'ab24813e2daad557f46e64a7fa5be756'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-424', 305, '', 'Tierno (Event Organizer Promotion 2016)', 'Ken Sugimori', 'ティエルノ', '72ce866987d6236e0e63e34d413fceff'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-423', 306, '', 'Trevor (Event Organizer Promotion 2016)', 'Ken Sugimori', 'トロバ', '9385ac767107357772cb7cc4b2b17afe'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-434', 307, '', 'Basic Darkness Energy (Pokemon Card Gym First Design Energy 2016)', null, '基本悪エネルギー', '44e018d1af4c51ed99ae61a405427840'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-436', 308, '', 'Basic Fairy Energy (Pokemon Card Gym First Design Energy 2016)', null, '基本フェアリーエネルギー', 'ec59d57be1763bc7609793996245541d'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-433', 309, '', 'Basic Fighting Energy (Pokemon Card Gym First Design Energy 2016)', null, '基本闘エネルギー', 'ca82cf7713a326fec9de509317f5205e'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-429', 310, '', 'Basic Fire Energy (Pokemon Card Gym First Design Energy 2016)', null, '基本炎エネルギー', '7f6699a25f95f6e56030aaf56be36bfd'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-428', 311, '', 'Basic Grass Energy (Pokemon Card Gym First Design Energy 2016)', null, '基本草エネルギー', '95400980cd85246854d773c79cbd5d26'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-431', 312, '', 'Basic Lightning Energy (Pokemon Card Gym First Design Energy 2016)', null, '基本雷エネルギー', 'd3803f46ace2cf97f319e6d0403b2905'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-435', 313, '', 'Basic Metal Energy (Pokemon Card Gym First Design Energy 2016)', null, '基本鋼エネルギー', '989a37546b8653dbdf1fd66679c22482'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-432', 314, '', 'Basic Psychic Energy (Pokemon Card Gym First Design Energy 2016)', null, '基本超エネルギー', '40a1f19fc2b8b8810089ac1327b26ac1'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-430', 315, '', 'Basic Water Energy (Pokemon Card Gym First Design Energy 2016)', null, '基本水エネルギー', 'd351f40a0014674492cc2489221deab9'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-437', 316, '', 'Champions Festival (World Championships 2016)', 'Naoki Saito', 'チャンピオンズフェスティバル', 'f4e09d13d9cd04190d7c0f3a4b09bc1b'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-426', 317, '', 'Double Dragon Energy (Mega Salamence Gym Battle 2016)', '5ban Graphics', 'ダブルドラゴンエネルギー', '4b478690f819228f98e6f5271413da29'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-453', 318, '', 'Gym Badge (Blaine)', 'Ryo Ueda', 'ジムバッジ', 'b193dd74d937abee730bd4aee39260de'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-447', 319, '', 'Gym Badge (Brock)', 'Ryo Ueda', 'ジムバッジ', '05008ded3049dceaab9ab8d310cd390a'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-450', 320, '', 'Gym Badge (Erika)', 'Ryo Ueda', 'ジムバッジ', '5ed3dc00344a0e5f7d4e79ef746023da'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-454', 321, '', 'Gym Badge (Giovanni)', 'Ryo Ueda', 'ジムバッジ', '397accedfe9c91fc72930be799053700'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-451', 322, '', 'Gym Badge (Koga)', 'Ryo Ueda', 'ジムバッジ', 'bcce4c917109e2c46e7ed217b44aef8b'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-449', 323, '', 'Gym Badge (Lt. Surge)', 'Ryo Ueda', 'ジムバッジ', '37c44c8717999c4704f8853ac26ece46'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-448', 324, '', 'Gym Badge (Misty)', 'Ryo Ueda', 'ジムバッジ', '6bb7633597a8703ab13bcd970109e336'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-452', 325, '', 'Gym Badge (Sabrina)', 'Ryo Ueda', 'ジムバッジ', 'e8bcd75a2c215a40cd53977c404b0426'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-444', 326, '', 'Basic Darkness Energy (20th Anniversary Festa 2016)', null, '基本悪エネルギー', 'a9f3f8e5eaa54900d5ca1c76113c91de'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-446', 327, '', 'Basic Fairy Energy (20th Anniversary Festa 2016)', null, '基本フェアリーエネルギー', '99ffa51667b783904d00480d0d80266d'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-443', 328, '', 'Basic Fighting Energy (20th Anniversary Festa 2016)', null, '基本闘エネルギー', '5491365b133a8ab02aaba7fdd96cbeb7'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-439', 329, '', 'Basic Fire Energy (20th Anniversary Festa 2016)', null, '基本炎エネルギー', '13747c9e2828aa28cd8871c6622bf1f0'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-438', 330, '', 'Basic Grass Energy (20th Anniversary Festa 2016)', null, '基本草エネルギー', 'ff73a6c522189ac723191805ec9faad7'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-441', 331, '', 'Basic Lightning Energy (20th Anniversary Festa 2016)', null, '基本雷エネルギー', 'b701472c09ddb2c5e21af3e63ac5865c'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-445', 332, '', 'Basic Metal Energy (20th Anniversary Festa 2016)', null, '基本鋼エネルギー', 'e6a35e46b2845814b7d5b6ac000c8db8'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-442', 333, '', 'Basic Psychic Energy (20th Anniversary Festa 2016)', null, '基本超エネルギー', 'ff2e5a0e3739f53b55cc4ff1083b2356'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-440', 334, '', 'Basic Water Energy (20th Anniversary Festa 2016)', null, '基本水エネルギー', '9ab054d5c926a245fd64ef07f8ed3d5c'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-456', 335, '', 'Magikarp (20th Anniversary Festa)', 'Saya Tsuruta', 'コイキング', '66bf592a77bae185a0300d3ecfb1baac'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-459', 336, '', 'Mew (20th Anniversary Festa)', 'Mitsuhiro Arita', 'ミュウ', '07dbeba68a8ee60ea8db06752a91c860'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-458', 337, '', 'Pikachu (20th Anniversary Festa)', 'Mitsuhiro Arita', 'ピカチュウ', 'f9ebe9213f5fc5c17859afa82d5419d6'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-455', 338, '', 'Teammates (20th Anniversary Festa)', 'Megumi Mizutani', 'センパイとコウハイ', 'ee73ff396a355b6013d08f1a1abaa4f3'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-460', 339, '', 'Victory Ring (20th Anniversary Festa) [Bronze]', '5ban Graphics', 'ビクトリーリング（銅）', 'aa9f3ea086190ac19d7a4d541e75a901'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-462', 340, '', 'Victory Ring (20th Anniversary Festa) [Gold]', '5ban Graphics', 'ビクトリーリング（金）', 'd15277c6c26df1b6e31ff41dbea2130a'),
  ('ja', 'tcgplayer-23908', 'cardcorpus-xy-promos-no-461', 341, '', 'Victory Ring (20th Anniversary Festa) [Silver]', '5ban Graphics', 'ビクトリーリング（銀）', '3a84d5c3f9c576337c922b0c10f23f02'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-501', 342, '', 'Illusion''s Zoroark (Pokemon Card Design Contest 2010 Selected Entry)', '2010 Pikachu Project', '幻影のゾロアーク', '733a7903a265943aa5ea4ec1991402db'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-505', 343, '', 'Illusion''s Zoroark (Pokemon Card Design Contest 2010) [3rd Grade]', 'Ryusuke Mori', '幻影のゾロアーク', '2f8281e8657274bd3dc3b1297274061b'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-506', 344, '', 'Illusion''s Zoroark (Pokemon Card Design Contest 2010) [4th Grade]', 'Kozue Omi', null, '688c11e9e6d27fe10c268a9146d308e9'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-511', 345, '', 'Illusion''s Zoroark (Pokemon Card Design Contest 2010) [CoroCoro Ichiban!]', 'Kazuki Yamane', '幻影のゾロアーク', 'de12232f1de6626d6b878f5c89a461b0'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-508', 346, '', 'Illusion''s Zoroark (Pokemon Card Design Contest 2010) [CoroCoro]', 'Kouhei Yoshihisa', '幻影のゾロアーク', '5387e141bc19510d90d8828c034227e0'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-500', 347, '', 'Illusion''s Zorua (Pokemon Card Design Contest 2010 Selected Entry)', '2010 Pikachu Project', '幻影のゾロア', '34e8c03339b1163b346584b54f3adbf1'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-503', 348, '', 'Illusion''s Zorua (Pokemon Card Design Contest 2010) [1st Grade]', 'Mayumi Fujimura', '幻影のゾロア', '3228d85041c365c9f8772493b7f1d442'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-504', 349, '', 'Illusion''s Zorua (Pokemon Card Design Contest 2010) [2nd Grade]', 'Kousuke Mori', '幻影のゾロア', '266d238266263b9d8dba8295a244cc64'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-502', 350, '', 'Illusion''s Zorua (Pokemon Card Design Contest 2010) [Kindergarten]', 'Megu Taniguchi', '幻影のゾロア', '48a97a78d4d98bf2526af878eaaab5bc'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-510', 351, '', 'Illusion''s Zorua (Pokemon Card Design Contest 2010) [Pokemon Fan]', 'Izumi Sakaga', '幻影のゾロア', '08272e00c79a3eae748f7a6ae89dc5f3'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-509', 352, '', 'Illusion''s Zorua (Pokemon Card Design Contest 2010) [Pucchigumi]', 'Miho Sugano', '幻影のゾロア', 'eff1630b13eca4e1f92de0dd78e5cedd'),
  ('ja', 'tcgplayer-24023', 'cardcorpus-legend-promos-no-507', 353, '', 'Illusion''s Zorua (Pokemon Card Design Contest 2010) [Televi-kun]', 'Yuta Koike', '幻影のゾロア', '0f9ce4a526635e16d67bfaddbc12e9ee'),
  ('ja', 'tcgplayer-24172', 'cardcorpus-miscellaneous-promos-touch-exchange', 354, '', 'Touch Exchange! (Battle Road Summer 2007)', 'Sumiyoshi Kizuki', 'タッチ交換！', '4eb4b831f99347ae1947df7ad9558c7a'),
  ('ja', 'tcgplayer-24205', 'cardcorpus-legend-promos-tropical-tidal-wave', 355, '', 'Tropical Tidal Wave (World Championships 2010)', 'Sumiyoshi Kizuki', 'トロピカルタイダルウェーブ', 'a8237f3ccb071155d2e707f5bd024eac'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-239', 356, '', 'Oshawott (Pokemon Smile School)', 'Ken Sugimori', null, '982d626d624fd79d5275356617c77c74'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-237', 357, '', 'Snivy (Pokemon Smile School)', 'Ken Sugimori', null, '190ed4536910d19095ace0f48b918a2b'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-238', 358, '', 'Tepig (Pokemon Smile School)', 'Ken Sugimori', null, 'de089ba75d7bfe02c9d9bdf1df142a91'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-240', 359, '', '_____''s Pikachu (Pokemon Center Birthday Campaign 2010) (Jumbo)', 'Kanako Eo', null, '41b1a47b69672609be20d0444f1cb3fb'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-244', 360, '', '_____''s Oshawott (Lawson Original Customization Jumbo Card)', '5ban Graphics', null, 'a5eae78b22f886c008a3dc6fd7f83cf3'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-243', 361, '', '_____''s Tepig (Lawson Original Customization Jumbo Card)', '5ban Graphics', null, 'bf1ffbb74a0c7ddca1220ea321b5d3b2'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-252', 362, '', 'Tropical Beach (World Championships 2011)', 'Naoki Saito', 'トロピカルビーチ', '2f94ee1603493f8be4fc6eef4969bc2b'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-255', 363, '', 'Heavy Ball (Battle Carnival 2011 Premier Stage)', 'Ryo Ueda', 'ヘビーボール', '59bd0b1843f0867f5ad26c4f643e7afc'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-254', 364, '', 'Level Ball (Battle Carnival 2011 Premier Stage)', '5ban Graphics', 'レベルボール', '192a1be0cae8796a36c672c5956b9931'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-257', 365, '', 'Victory Cup (Battle Carnival 2011) [2nd Place]', '5ban Graphics', 'ビクトリーカップ', '7d1c2fcda8eb4b880d5a33c5b0f05c73'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-256', 366, '', 'Victory Cup (Battle Carnival 2011) [3rd Place]', '5ban Graphics', 'ビクトリーカップ', 'cf924eaca9707375a51012debd128504'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-258', 367, '', 'Victory Cup (Battle Carnival 2011) [Winner]', '5ban Graphics', 'ビクトリーカップ', 'e8204680145b783448e41020d20ba584'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-269', 368, '', 'Keldeo EX (2012)', 'Toyste Beach', null, '041615338f89a1136b7153d1a65b7175'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-262', 369, '', 'Enhanced Hammer (Battle Carnival 2012 Spring Premier Stage)', 'Ryo Ueda', '改造ハンマー', '279842ed6fe02dc3381c01a9df198792'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-261', 370, '', 'Max Potion (Battle Carnival 2012 Spring Premier Stage)', '5ban Graphics', 'まんたんのくすり', '6e0031a1b055b7c642905be27460ebbf'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-264', 371, '', 'Victory Cup (Battle Carnival 2012 Spring) [2nd Place]', '5ban Graphics', 'ビクトリーカップ', '8abe9561eed0e95b14ed2a3e212eb5eb'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-263', 372, '', 'Victory Cup (Battle Carnival 2012 Spring) [3rd Place]', '5ban Graphics', 'ビクトリーカップ', '3f7f9d1f68942bcf21e473372dfad4d4'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-265', 373, '', 'Victory Cup (Battle Carnival 2012 Spring) [Winner]', '5ban Graphics', 'ビクトリーカップ', '403a2a19fa77a499f3b4a11acdf597ab'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-270', 374, '', 'Tropical Beach (World Championships 2012)', 'Naoki Saito', 'トロピカルビーチ', '37f0fa48260499d70ec4f47655a4dd64'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-272', 375, '', 'Team Plasma Badge (Battle Carnival 2012 Autumn)', '5ban Graphics', 'プラズマ団バッジ', '8971f9e8f0bc5c066797c575fff033de'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-274', 376, '', 'Victory Cup (Battle Carnival 2012 Autumn) [2nd Place]', '5ban Graphics', 'ビクトリーカップ', '36e16fe25bee0f83318800aedac7d6d8'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-273', 377, '', 'Victory Cup (Battle Carnival 2012 Autumn) [3rd Place]', '5ban Graphics', 'ビクトリーカップ', '2e00171620022070d38a702f9c0cc5a6'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-275', 378, '', 'Victory Cup (Battle Carnival 2012 Autumn) [Winner]', '5ban Graphics', 'ビクトリーカップ', 'ee1c27d72c7b0d200ab99264a5a86d5c'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-271', 379, '', '_____''s Pikachu (Pokemon Center Birthday Campaign 2012) (Jumbo)', 'Naoki Saito', null, 'e71409b8f7ffa328bda7a859b22483c5'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-284', 380, '', 'Pikachu (Pokemon Center Nagoya Relocation) (Jumbo)', 'Kagemaru Himeno', null, 'd3571313ed643db285795002acb17994'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-286', 381, '', 'Mewtwo EX (BEAMS x Pokemon 2013) (Jumbo)', 'Toyste Beach', null, '1107e0ab691b277e2745aeaa025a9d42'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-287', 382, '', 'Darkrai EX (Battle Carnival 2013 Spring)', 'Toyste Beach', null, '4eab3a046f3b442a2d92bcb37aabf83f'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-289', 383, '', 'Mewtwo EX (Battle Carnival 2013 Spring)', 'Toyste Beach', null, 'f0116fb2816e0047e60d736d30cb38a0'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-288', 384, '', 'Silver Mirror (Battle Carnival 2013 Spring Premier Stage)', '5ban Graphics', null, '0d7bf381a47daebc2e76892661d40ffd'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-291', 385, '', 'Victory Cup (Battle Carnival 2013 Spring) [2nd Place]', '5ban Graphics', null, '308fde8c972a6f027e77438afe38c9d0'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-290', 386, '', 'Victory Cup (Battle Carnival 2013 Spring) [3rd Place]', '5ban Graphics', null, 'e5760241966182c92e851c892fb3c6ed'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-292', 387, '', 'Victory Cup (Battle Carnival 2013 Spring) [Winner]', '5ban Graphics', null, '7088f65dbc0f8bd575f91835cf962661'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-293', 388, '', 'Champions Festival (World Championships 2013)', 'Naoki Saito', 'チャンピオンズフェスティバル', '9f2accbde98313104d57528f7798b412'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-294', 389, '', 'Keldeo EX (Pokemon Game Show 2013 Mystery Card Battle)', 'Toyste Beach', null, '053a1e4f022bc3e2dddfe1866b4c3d72'),
  ('ja', 'tcgplayer-24342', 'cardcorpus-black-white-promos-no-295', 390, '', 'Rayquaza EX (Pokemon Game Show 2013 Mystery Card Battle)', 'Eske Yoshinob', null, 'ac8fdedd008b851d74303438668c7a2d'),
  ('ja', 'tcgplayer-24423', 'cardcorpus-mega-evolution-promos-077', 391, '077', 'Jumbo Ice Cream (Event Organizer Trainer''s Pack 2026)', 'AYUMI ODASHIMA', 'ジャンボアイス', '5d5b171f1f633105b699df998e3b68b5'),
  ('ja', 'tcgplayer-24423', 'cardcorpus-mega-evolution-promos-078', 392, '078', 'Ultra Ball (Event Organizer Trainer''s Pack 2026)', 'Ayaka Yoshida', 'ハイパーボール', '6e5d921e68581d8a034bbed79bbe90d5'),
  ('ja', 'tcgplayer-24423', 'cardcorpus-mega-evolution-promos-079', 393, '079', 'Rare Candy (Event Organizer Trainer''s Pack 2026)', 'Studio Bora Inc.', 'ふしぎなアメ', '41deaed43a60fbf83ab15d0f9d5bf5c9'),
  ('ja', 'tcgplayer-24423', 'cardcorpus-mega-evolution-promos-080', 394, '080', 'Pokegear 3.0 (Event Organizer Trainer''s Pack 2026)', 'Toyste Beach', 'ポケギア3.0', '41939eb5f395e3a2c54ba424105e91f2'),
  ('ja', 'tcgplayer-24423', 'cardcorpus-mega-evolution-promos-081', 395, '081', 'Air Balloon (Event Organizer Trainer''s Pack 2026)', 'Studio Bora Inc.', 'ふうせん', 'c72aae00b9114e552db771a1a07f201b'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-ef5cd5', 396, '', 'No.1 Trainer (1st Official Pokemon Card Game Tournament)', 'Mitsuhiro Arita', 'No.1トレーナー', 'd725a5e8e2ebb1dd7026d851c8dcd95b'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-7fdf5b', 397, '', 'No.1 Trainer (Lizardon Mega Battle)', 'Mitsuhiro Arita', null, 'd6a2633c108e282ecbac95c4dd54c14d'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-665dda', 398, '', 'No.2 Trainer (1st Official Pokemon Card Game Tournament)', 'Mitsuhiro Arita', 'No.2トレーナー', '7eabf5db2397b52b788ce2df90a047ee'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-52c410', 399, '', 'No.2 Trainer (Lizardon Mega Battle)', 'Mitsuhiro Arita', 'No.2トレーナー', 'b0bcd272064b0d83d748169c3bbec931'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-4fc40c', 400, '', 'No.3 Trainer (1st Official Pokemon Card Game Tournament)', 'Mitsuhiro Arita', 'No.3トレーナー', '93e11fcf741a24939120c62deeab76f2'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-dbdecd', 401, '', 'No.3 Trainer (Lizardon Mega Battle)', 'Mitsuhiro Arita', 'No.3トレーナー', 'a0f750b797ab0c293c2312e00346adad'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-38dff7', 402, '', 'No.1 Trainer (Kamex Mega Battle)', 'Mitsuhiro Arita', 'No.1トレーナー', 'b51a52461db51ee539626c2b0bafef65'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-8d2434', 403, '', 'No.2 Trainer (Kamex Mega Battle)', 'Mitsuhiro Arita', 'No.2トレーナー', 'b4f6bf867f5cf42f74e6c31d03fb7edd'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-1e37c9', 404, '', 'No.3 Trainer (Kamex Mega Battle)', 'Mitsuhiro Arita', 'No.3トレーナー', '308faa3a43ca5234b8e4e9be704a049e'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-a97cec', 405, '', 'No.1 Trainer (Challenge Road 1999) [Junior]', 'Hiromi Ito & Ken Sugimori', null, 'a75f72cc130859182aaa5a27b8052196'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-77e9e0', 406, '', 'No.1 Trainer (Challenge Road 1999) [Senior]', 'Hideki Kazama', null, 'd9588fb9d8f04643e741d944046841f0'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-08866b', 407, '', 'No.2 Trainer (Challenge Road 1999)', 'Hideki Kazama', null, '8d9edfbd0afd2965c50ccb3a493fa584'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-5c1fd2', 408, '', 'No.3 Trainer (Challenge Road 1999) [Junior]', 'Hiromi Ito & Ken Sugimori', null, '5607ebd476232c6ed932e62e39a3344c'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-ef9ccd', 409, '', 'No.3 Trainer (Challenge Road 1999) [Senior]', 'Hideki Kazama', null, '4aaa6bb96500eca47c99b811878f6286'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-108be1', 410, '', 'No.1 Trainer (World Challenge 2000) [Senior, Girl]', 'Ken Sugimori', null, 'a90bfbaab668e67737873bcad996ae5e'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-8040bb', 411, '', 'No.2 Trainer (World Challenge 2000) [Senior, Boy]', 'Ken Sugimori', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-4b96f4', 412, '', 'No.3 Trainer (World Challenge 2000) [Senior, Boy]', 'Ken Sugimori', null, '31621665d441bf2b607a528e40378bb2'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-c23d14', 413, '', 'No.1 Trainer (World Challenge 2000) [Junior, Boy]', 'Ken Sugimori', null, 'ec8f8f5921fd91ae456efac1381d6917'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-8e85b1', 414, '', 'No.1 Trainer (World Challenge 2000) [Junior, Girl]', 'Ken Sugimori', null, '282134201dcb121f062ec80645107186'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-d0b30d', 415, '', 'No.1 Trainer (World Challenge 2000) [Senior, Boy]', 'Ken Sugimori', null, '92006796155f3e3c563c330ece452b1e'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-f1b9fe', 416, '', 'No.2 Trainer (World Challenge 2000) [Junior, Boy]', 'Ken Sugimori', null, '63191be3a1941521eb33f1ac249d5f26'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-f94e8b', 417, '', 'No.2 Trainer (World Challenge 2000) [Junior, Girl]', 'Ken Sugimori', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-dea59d', 418, '', 'No.3 Trainer (World Challenge 2000) [Junior, Boy]', 'Ken Sugimori', null, '25803e72ef4c5c1b93c3f86cd5380d82'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-9c3bc6', 419, '', 'No.3 Trainer (World Challenge 2000) [Junior, Girl]', 'Ken Sugimori', null, '6c847df6435b164ebe3be55c6277e631'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-b1988d', 420, '', 'No.1 Trainer (World Challenge 2000 Best in Japan) [Junior]', 'Ken Sugimori', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-70abc7', 421, '', 'No.1 Trainer (World Challenge 2000 Best in Japan) [Senior]', 'Ken Sugimori', null, '03381ca516384cfdfdb432464dbd5b39'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-705140', 422, '', 'No.2 Trainer (World Challenge 2000 Best in Japan) [Junior]', 'Ken Sugimori', null, '73db53cd865dfbea6458190b22804e87'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-dec8a3', 423, '', 'No.2 Trainer (World Challenge 2000 Best in Japan) [Senior]', 'Ken Sugimori', null, 'c13112a8bb8c90b598e5c44a8f0b5e92'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-52e3ef', 424, '', 'No.3 Trainer (World Challenge 2000 Best in Japan) [Junior]', 'Ken Sugimori', null, 'bb5af7e3f7cf230c0bad8f0e9054cee3'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-9fe4d8', 425, '', 'No.3 Trainer (World Challenge 2000 Best in Japan) [Senior]', 'Ken Sugimori', null, '5cc89cf632624692b1aa58f4b3c041d7'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-7bd0f9', 426, '', 'No.1 Trainer (Neo Spring Road 2001 Best in Japan) [Junior]', 'Takumi Akabane', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-ea538b', 427, '', 'No.1 Trainer (Neo Spring Road 2001 Best in Japan) [Senior]', 'Takumi Akabane', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-ed45dc', 428, '', 'No.1 Trainer (Neo Spring Road 2001)', 'Ken Sugimori', null, '827a37a1610154b31fe97c1074fcbaae'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-e92d45', 429, '', 'No.1 Trainer (Neo Summer Road 2001 Best in Japan) [Junior]', 'Takumi Akabane', null, 'c5a85d0cbd995cf345ba258d625b0bfc'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer', 430, '', 'No.1 Trainer (Neo Summer Road 2001 Best in Japan) [Senior]', 'Takumi Akabane', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-6eb807', 431, '', 'No.1 Trainer (Neo Summer Road 2001)', 'Ken Sugimori', null, 'acfea47f9bfce3cd3ad2dc969960b215'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-cb5547', 432, '', 'No.2 Trainer (Neo Spring Road 2001 Best in Japan) [Junior]', 'Takumi Akabane', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-c641ad', 433, '', 'No.2 Trainer (Neo Spring Road 2001 Best in Japan) [Senior]', 'Takumi Akabane', null, 'd43d97cd79132b2432d856391a8a60de'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-1cb5cf', 434, '', 'No.2 Trainer (Neo Spring Road 2001)', 'Ken Sugimori', null, '01131ef47ce40f97e58dbfbb02ac2ad1'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-aa130c', 435, '', 'No.2 Trainer (Neo Summer Road 2001 Best in Japan) [Junior]', 'Takumi Akabane', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-8cb245', 436, '', 'No.2 Trainer (Neo Summer Road 2001 Best in Japan) [Senior]', 'Takumi Akabane', null, '427321e47065930671241805b6ca6e5c'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-2-trainer-59ce66', 437, '', 'No.2 Trainer (Neo Summer Road 2001)', 'Ken Sugimori', null, '16f292a23b3169d7d53b28bd36eba496'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-705547', 438, '', 'No.3 Trainer (Neo Spring Road 2001 Best in Japan) [Junior]', 'Takumi Akabane', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-820107', 439, '', 'No.3 Trainer (Neo Spring Road 2001 Best in Japan) [Senior]', 'Takumi Akabane', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-d861d2', 440, '', 'No.3 Trainer (Neo Spring Road 2001) [Boy]', 'Ken Sugimori', null, '88e1fdeb08a8561ab68aa1941d8a621d'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-bf7ea0', 441, '', 'No.3 Trainer (Neo Spring Road 2001) [Girl]', 'Ken Sugimori', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-bdfcd1', 442, '', 'No.3 Trainer (Neo Summer Road 2001 Best in Japan) [Junior]', 'Takumi Akabane', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-1e9ff9', 443, '', 'No.3 Trainer (Neo Summer Road 2001 Best in Japan) [Senior]', 'Takumi Akabane', null, '609ef05161347fb80aaffb0eeed4171c'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-ff04b2', 444, '', 'No.3 Trainer (Neo Summer Road 2001) [Boy]', 'Ken Sugimori', null, '5fdfaf3e1c2cbb4a790889749218d249'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-1184c6', 445, '', 'No.3 Trainer (Neo Summer Road 2001) [Girl]', 'Ken Sugimori', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-331a8d', 446, '', 'No.1 Trainer (Battle Road Spring 2002) [Boy]', 'Ken Sugimori', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-7287a3', 447, '', 'No.1 Trainer (Battle Road Spring 2002) [Girl]', 'Ken Sugimori', null, '71ef60b3d186821dd7c62fba20290644'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-18e6e3', 448, '', 'No.1 Trainer (Battle Road Summer 2002) [Boy]', 'Ken Sugimori', null, '97a16d60fffcb9aca262e8148bae0e54'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-55666e', 449, '', 'No.1 Trainer (Battle Road Summer 2002) [Girl]', 'Ken Sugimori', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-fd0187', 450, '', 'No.3 Trainer (Battle Road Spring 2002) [Boy]', 'Ken Sugimori', null, 'd9e88bc913add23d1aa5b366145193a8'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-ce6fdc', 451, '', 'No.3 Trainer (Battle Road Spring 2002) [Girl]', 'Ken Sugimori', null, '10af3093819650e4a448d3a9bf486d9e'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer', 452, '', 'No.3 Trainer (Battle Road Summer 2002) [Boy]', 'Ken Sugimori', null, '8ac678ef9cb6604278ba64f346157fbd'),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-66433e', 453, '', 'No.3 Trainer (Battle Road Summer 2002) [Girl]', 'Ken Sugimori', null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-ff4126', 454, '', 'No.1 Trainer (Battle Road Summer 2002 Best in Japan) [Junior]', null, null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-1-trainer-0752bb', 455, '', 'No.1 Trainer (Battle Road Summer 2002 Best in Japan) [Senior]', null, null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-3915ea', 456, '', 'No.3 Trainer (Battle Road Summer 2002 Best in Japan) [Junior]', null, null, null),
  ('ja', 'tcgplayer-24521', 'cardcorpus-miscellaneous-promos-no-3-trainer-aab99c', 457, '', 'No.3 Trainer (Battle Road Summer 2002 Best in Japan) [Senior]', null, null, null);

-- Facts first, so the trigger on cards gives each card its artist and picture.
insert into public.card_facts (language, tcgdex_id, artist, rarity, name_ja, picture)
select language, tcgdex_id, artist, 'Promo', name_ja, picture from added_promos;

insert into public.cards (language, tcgdex_id, set_id, name, number, sort_number, variant)
select a.language, a.tcgdex_id, s.id, a.name, a.number,
       -- Cards without a printed number come after the set's own, oldest first.
       case when a.number ~ '[0-9]' then public.card_sort_number(a.number) else 20000 + a.position end,
       'normal'
from added_promos a
join public.card_sets s on s.language = a.language and s.tcgdex_id = a.set_id;

update public.card_sets s set total_cards = s.total_cards, updated_at = now()
where s.total_cards is not null
  and exists (select 1 from public.cards c where c.set_id = s.id and c.tcgdex_id like 'cardcorpus-%');

drop table added_promos;

-- Five Japanese promos MyBinder has without a picture, found while comparing.
insert into public.card_facts as f (language, tcgdex_id, artist, name_ja, picture)
values
  ('ja', 'tcgplayer-617400', 'Yusuke Shimada', null, '7bbe568b031627e754b0f807adbdef3a'),
  ('ja', 'tcgplayer-617373', 'Masahiko Ishii', null, '2c39a10c2a882ec35d1835c868b63d91'),
  ('ja', 'tcgplayer-617420', 'Shin-ichi Yoshida', null, '5ddfd534982b1bab409fdf90b1f6558a'),
  ('ja', 'tcgplayer-617433', 'Kouki Saitou', 'ゾロアークと伝説ポケモン', '39ceca36b4a18e147cf3bec09ae7ce59'),
  ('ja', 'tcgplayer-714042', 'Toyste Beach', 'メガターボ', '5aabee47d976c51ceb3a677e9818c1cd')
on conflict (language, tcgdex_id) do update set
  artist = coalesce(f.artist, excluded.artist), name_ja = coalesce(f.name_ja, excluded.name_ja), picture = excluded.picture;

-- 3. Trading Card Game Classic -----------------------------------------------

insert into public.verified_sets (tcgdex_id, language, series_name, release_date, date_precision)
values ('tcgplayer-23323', 'en', 'Scarlet & Violet', '2023-11-17', 'day');

insert into public.card_facts (language, tcgdex_id, artist)
select 'en', 'tcgplayer-' || card, g.artist
from (values
  ('5ban Graphics', '528200 528207 528225'),
  ('DemizuPosuka', '527891'),
  ('Eri Yamaki', '527903'),
  ('Hasuno', '527944'),
  ('Hitoshi Ariga', '527947 528027'),
  ('Jiro Sasumo', '527939'),
  ('Kagemaru Himeno', '527887'),
  ('Kasumi Matsuda', '528184'),
  ('Keiji Kinebuchi', '527909 527926 527945 527946 527957 527974 528016 528017'),
  ('Ken Sugimori', '527884 527888 527902 527907 527912 527913 527917 527948 527954 527960 527962 527987 527988 528002 528003 528004 528014 528020 528022'),
  ('Kouki Saitou', '527950 528005'),
  ('Ligton', '527940'),
  ('Mitsuhiro Arita', '527883 527885 527936 527937 527938 527941 527943 527949 527951 527952 527985 527991 527992 527996'),
  ('Naoki Saito', '527900'),
  ('Naoyo Kimura', '527989'),
  ('OOYAMA', '528000'),
  ('PLANETA Hiiragi', '527905 527998'),
  ('PLANETA Tsuji', '527942'),
  ('Ryo Ueda', '527910 527958 528018'),
  ('Sanosuke Sakuma', '527911 527959 528019'),
  ('Sekio', '527893'),
  ('Shigenori Negishi', '527894 527898 527899'),
  ('Shin Nagasawa', '527990'),
  ('Studio Bora Inc.', '527920 527968 528024'),
  ('Suwama Chiaki', '527994 527999'),
  ('Tomokazu Komiya', '527895'),
  ('Toyste Beach', '527916 527918 527919 527961 527967 527972 528021 528023 528026 528028'),
  ('Yuka Morii', '527886'),
  ('Yukiko Baba', '527901'),
  ('nagimiso', '527908 527955 528015'),
  ('sadaji', '527921 527970 528025')
) g(artist, cards), unnest(string_to_array(g.cards, ' ')) card;

select public.ingest_tcgplayer_extras($classic${"language": "en", "group": 23323, "exclude": [], "set": {"id": "tcgplayer-23323", "name": "Trading Card Game Classic", "releaseDate": "2023-11-17"}, "cards": [
  {"id": "tcgplayer-527883", "localId": "001", "name": "Bulbasaur", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527883", "tcgplayerId": 527883},
  {"id": "tcgplayer-527884", "localId": "002", "name": "Ivysaur", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527884", "tcgplayerId": 527884},
  {"id": "tcgplayer-527885", "localId": "003", "name": "Venusaur", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527885", "tcgplayerId": 527885},
  {"id": "tcgplayer-527886", "localId": "004", "name": "Paras", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527886", "tcgplayerId": 527886},
  {"id": "tcgplayer-527887", "localId": "005", "name": "Parasect", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527887", "tcgplayerId": 527887},
  {"id": "tcgplayer-527888", "localId": "006", "name": "Scyther", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527888", "tcgplayerId": 527888},
  {"id": "tcgplayer-527891", "localId": "007", "name": "Pinsir", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527891", "tcgplayerId": 527891},
  {"id": "tcgplayer-527893", "localId": "008", "name": "Sandshrew", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527893", "tcgplayerId": 527893},
  {"id": "tcgplayer-527894", "localId": "009", "name": "Sandslash", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527894", "tcgplayerId": 527894},
  {"id": "tcgplayer-527895", "localId": "010", "name": "Onix", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527895", "tcgplayerId": 527895},
  {"id": "tcgplayer-527898", "localId": "011", "name": "Hitmonlee", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527898", "tcgplayerId": 527898},
  {"id": "tcgplayer-527899", "localId": "012", "name": "Hitmonchan", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527899", "tcgplayerId": 527899},
  {"id": "tcgplayer-527900", "localId": "013", "name": "Doduo", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527900", "tcgplayerId": 527900},
  {"id": "tcgplayer-527901", "localId": "014", "name": "Dodrio", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527901", "tcgplayerId": 527901},
  {"id": "tcgplayer-527902", "localId": "015", "name": "Chansey", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527902", "tcgplayerId": 527902},
  {"id": "tcgplayer-527903", "localId": "016", "name": "Snorlax", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527903", "tcgplayerId": 527903},
  {"id": "tcgplayer-527905", "localId": "017", "name": "Lugia ex", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527905", "tcgplayerId": 527905},
  {"id": "tcgplayer-527907", "localId": "018", "name": "Bill (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527907", "tcgplayerId": 527907},
  {"id": "tcgplayer-527908", "localId": "019", "name": "Boss's Orders [Giovanni] (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527908", "tcgplayerId": 527908},
  {"id": "tcgplayer-527909", "localId": "020", "name": "Computer Search (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527909", "tcgplayerId": 527909},
  {"id": "tcgplayer-527910", "localId": "021", "name": "Poke Ball (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527910", "tcgplayerId": 527910},
  {"id": "tcgplayer-527911", "localId": "022", "name": "Pokemon Fan Club (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527911", "tcgplayerId": 527911},
  {"id": "tcgplayer-527912", "localId": "023", "name": "Pokemon Nurse", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527912", "tcgplayerId": 527912},
  {"id": "tcgplayer-527913", "localId": "024", "name": "Professor Oak (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527913", "tcgplayerId": 527913},
  {"id": "tcgplayer-527916", "localId": "025", "name": "Rare Candy (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527916", "tcgplayerId": 527916},
  {"id": "tcgplayer-527917", "localId": "026", "name": "Rocket's Admin. (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527917", "tcgplayerId": 527917},
  {"id": "tcgplayer-527918", "localId": "027", "name": "Sun Seed", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527918", "tcgplayerId": 527918},
  {"id": "tcgplayer-527919", "localId": "028", "name": "Super Rod (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527919", "tcgplayerId": 527919},
  {"id": "tcgplayer-527920", "localId": "029", "name": "Switch (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527920", "tcgplayerId": 527920},
  {"id": "tcgplayer-527921", "localId": "030", "name": "Ultra Ball (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527921", "tcgplayerId": 527921},
  {"id": "tcgplayer-527924", "localId": "033", "name": "Basic Grass Energy", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527924", "tcgplayerId": 527924},
  {"id": "tcgplayer-527925", "localId": "034", "name": "Basic Fighting Energy", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527925", "tcgplayerId": 527925},
  {"id": "tcgplayer-527926", "localId": "032", "name": "Double Colorless Energy (CLV)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527926", "tcgplayerId": 527926},
  {"id": "tcgplayer-527936", "localId": "001", "name": "Charmander", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527936", "tcgplayerId": 527936},
  {"id": "tcgplayer-527937", "localId": "002", "name": "Charmeleon", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527937", "tcgplayerId": 527937},
  {"id": "tcgplayer-527938", "localId": "003", "name": "Charizard", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527938", "tcgplayerId": 527938},
  {"id": "tcgplayer-527939", "localId": "004", "name": "Ponyta", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527939", "tcgplayerId": 527939},
  {"id": "tcgplayer-527940", "localId": "005", "name": "Rapidash", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527940", "tcgplayerId": 527940},
  {"id": "tcgplayer-527941", "localId": "006", "name": "Magmar", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527941", "tcgplayerId": 527941},
  {"id": "tcgplayer-527942", "localId": "007", "name": "Ho-oh ex", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527942", "tcgplayerId": 527942},
  {"id": "tcgplayer-527943", "localId": "008", "name": "Pikachu", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527943", "tcgplayerId": 527943},
  {"id": "tcgplayer-527944", "localId": "009", "name": "Raichu", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527944", "tcgplayerId": 527944},
  {"id": "tcgplayer-527945", "localId": "010", "name": "Voltorb", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527945", "tcgplayerId": 527945},
  {"id": "tcgplayer-527946", "localId": "011", "name": "Electrode", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527946", "tcgplayerId": 527946},
  {"id": "tcgplayer-527947", "localId": "012", "name": "Zapdos", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527947", "tcgplayerId": 527947},
  {"id": "tcgplayer-527948", "localId": "013", "name": "Clefairy", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527948", "tcgplayerId": 527948},
  {"id": "tcgplayer-527949", "localId": "014", "name": "Clefable", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527949", "tcgplayerId": 527949},
  {"id": "tcgplayer-527950", "localId": "016", "name": "Stantler", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527950", "tcgplayerId": 527950},
  {"id": "tcgplayer-527951", "localId": "017", "name": "Miltank", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527951", "tcgplayerId": 527951},
  {"id": "tcgplayer-527952", "localId": "015", "name": "Dunsparce", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527952", "tcgplayerId": 527952},
  {"id": "tcgplayer-527954", "localId": "018", "name": "Bill (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527954", "tcgplayerId": 527954},
  {"id": "tcgplayer-527955", "localId": "019", "name": "Boss's Orders [Giovanni] (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527955", "tcgplayerId": 527955},
  {"id": "tcgplayer-527957", "localId": "020", "name": "Computer Search (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527957", "tcgplayerId": 527957},
  {"id": "tcgplayer-527958", "localId": "021", "name": "Poke Ball (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527958", "tcgplayerId": 527958},
  {"id": "tcgplayer-527959", "localId": "022", "name": "Pokemon Fan Club (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527959", "tcgplayerId": 527959},
  {"id": "tcgplayer-527960", "localId": "023", "name": "Professor Oak (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527960", "tcgplayerId": 527960},
  {"id": "tcgplayer-527961", "localId": "024", "name": "Rare Candy (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527961", "tcgplayerId": 527961},
  {"id": "tcgplayer-527962", "localId": "025", "name": "Rocket's Admin. (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527962", "tcgplayerId": 527962},
  {"id": "tcgplayer-527967", "localId": "027", "name": "Super Rod (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527967", "tcgplayerId": 527967},
  {"id": "tcgplayer-527968", "localId": "029", "name": "Switch (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527968", "tcgplayerId": 527968},
  {"id": "tcgplayer-527970", "localId": "030", "name": "Ultra Ball (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527970", "tcgplayerId": 527970},
  {"id": "tcgplayer-527972", "localId": "026", "name": "Scorching Charcoal", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527972", "tcgplayerId": 527972},
  {"id": "tcgplayer-527974", "localId": "032", "name": "Double Colorless Energy (CLC)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527974", "tcgplayerId": 527974},
  {"id": "tcgplayer-527983", "localId": "033", "name": "Basic Fire Energy", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527983", "tcgplayerId": 527983},
  {"id": "tcgplayer-527984", "localId": "034", "name": "Basic Lightning Energy", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527984", "tcgplayerId": 527984},
  {"id": "tcgplayer-527985", "localId": "001", "name": "Squirtle", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527985", "tcgplayerId": 527985},
  {"id": "tcgplayer-527987", "localId": "002", "name": "Wartortle", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527987", "tcgplayerId": 527987},
  {"id": "tcgplayer-527988", "localId": "003", "name": "Blastoise", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527988", "tcgplayerId": 527988},
  {"id": "tcgplayer-527989", "localId": "004", "name": "Staryu", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527989", "tcgplayerId": 527989},
  {"id": "tcgplayer-527990", "localId": "005", "name": "Starmie", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527990", "tcgplayerId": 527990},
  {"id": "tcgplayer-527991", "localId": "006", "name": "Magikarp", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527991", "tcgplayerId": 527991},
  {"id": "tcgplayer-527992", "localId": "007", "name": "Gyarados", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527992", "tcgplayerId": 527992},
  {"id": "tcgplayer-527994", "localId": "008", "name": "Lapras", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527994", "tcgplayerId": 527994},
  {"id": "tcgplayer-527996", "localId": "009", "name": "Articuno", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527996", "tcgplayerId": 527996},
  {"id": "tcgplayer-527998", "localId": "010", "name": "Suicune ex", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527998", "tcgplayerId": 527998},
  {"id": "tcgplayer-527999", "localId": "011", "name": "Drowzee", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/527999", "tcgplayerId": 527999},
  {"id": "tcgplayer-528000", "localId": "012", "name": "Hypno", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528000", "tcgplayerId": 528000},
  {"id": "tcgplayer-528002", "localId": "014", "name": "Mewtwo", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528002", "tcgplayerId": 528002},
  {"id": "tcgplayer-528003", "localId": "015", "name": "Lt. Surge's Rattata", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528003", "tcgplayerId": 528003},
  {"id": "tcgplayer-528004", "localId": "016", "name": "Lt. Surge's Raticate", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528004", "tcgplayerId": 528004},
  {"id": "tcgplayer-528005", "localId": "017", "name": "Kangaskhan", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528005", "tcgplayerId": 528005},
  {"id": "tcgplayer-528014", "localId": "018", "name": "Bill (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528014", "tcgplayerId": 528014},
  {"id": "tcgplayer-528015", "localId": "019", "name": "Boss's Orders [Giovanni] (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528015", "tcgplayerId": 528015},
  {"id": "tcgplayer-528016", "localId": "020", "name": "Computer Search (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528016", "tcgplayerId": 528016},
  {"id": "tcgplayer-528017", "localId": "032", "name": "Double Colorless Energy (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528017", "tcgplayerId": 528017},
  {"id": "tcgplayer-528018", "localId": "023", "name": "Poke Ball (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528018", "tcgplayerId": 528018},
  {"id": "tcgplayer-528019", "localId": "024", "name": "Pokemon Fan Club (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528019", "tcgplayerId": 528019},
  {"id": "tcgplayer-528020", "localId": "025", "name": "Professor Oak (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528020", "tcgplayerId": 528020},
  {"id": "tcgplayer-528021", "localId": "026", "name": "Rare Candy (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528021", "tcgplayerId": 528021},
  {"id": "tcgplayer-528022", "localId": "027", "name": "Rocket's Admin. (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528022", "tcgplayerId": 528022},
  {"id": "tcgplayer-528023", "localId": "028", "name": "Super Rod (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528023", "tcgplayerId": 528023},
  {"id": "tcgplayer-528024", "localId": "029", "name": "Switch (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528024", "tcgplayerId": 528024},
  {"id": "tcgplayer-528025", "localId": "030", "name": "Ultra Ball (CLB)", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528025", "tcgplayerId": 528025},
  {"id": "tcgplayer-528026", "localId": "021", "name": "Drops in the Ocean", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528026", "tcgplayerId": 528026},
  {"id": "tcgplayer-528027", "localId": "022", "name": "Fisherman", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528027", "tcgplayerId": 528027},
  {"id": "tcgplayer-528028", "localId": "028", "name": "Super Scoop Up", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528028", "tcgplayerId": 528028},
  {"id": "tcgplayer-528184", "localId": "013", "name": "Mr. Mime", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528184", "tcgplayerId": 528184},
  {"id": "tcgplayer-528200", "localId": "031", "name": "VS Seeker (CLB)", "rarity": "Holo Rare", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528200", "tcgplayerId": 528200},
  {"id": "tcgplayer-528201", "localId": "033", "name": "Basic Water Energy", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528201", "tcgplayerId": 528201},
  {"id": "tcgplayer-528203", "localId": "034", "name": "Basic Psychic Energy", "rarity": "Classic Collection", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528203", "tcgplayerId": 528203},
  {"id": "tcgplayer-528207", "localId": "031", "name": "VS Seeker (CLC)", "rarity": "Holo Rare", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528207", "tcgplayerId": 528207},
  {"id": "tcgplayer-528225", "localId": "031", "name": "VS Seeker (CLV)", "rarity": "Holo Rare", "image": "https://tcgplayer-cdn.tcgplayer.com/product/528225", "tcgplayerId": 528225}
]}$classic$::jsonb)
-- An empty database gets its catalog, Classic included, from the import jobs.
where exists (select 1 from public.card_sets where language = 'en');
