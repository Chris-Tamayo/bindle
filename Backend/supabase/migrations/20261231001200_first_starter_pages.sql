-- The first 26 starter pages, all designed by Chris, who approved them on 2026-12-23.
-- Starter pages, written by Backend/scripts/starter-pages.py. To take one down:
-- update public.pages set visibility = 'private' where id = '<id>';
-- A database with no catalog yet (tests, a new install) skips them.
do $do$ begin
  if not exists (select 1 from public.cards) then return; end if;
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000001",
  "title": "Under the sea",
  "description": "",
  "tags": [
    "water",
    "ocean",
    "illustration rare"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH182",
      "name": "Vaporeon VMAX"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-204",
      "name": "Marill"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571715",
      "name": "Lapras"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-175",
      "name": "Phione"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-171",
      "name": "Wartortle"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-178",
      "name": "Wattrel"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-205",
      "name": "Clauncher"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-189",
      "name": "Mantyke"
    },
    {
      "language": "en",
      "tcgdexId": "sv06.5-067",
      "name": "Horsea"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000006",
  "title": "A day in town",
  "description": "",
  "tags": [
    "city",
    "people"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv02-264",
      "name": "Squawkabilly ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-181",
      "name": "Chatot"
    },
    {
      "language": "en",
      "tcgdexId": "sv07-155",
      "name": "Archaludon"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-202",
      "name": "Scovillain"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-182",
      "name": "Probopass"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-258",
      "name": "Skeledirge ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-219",
      "name": "Sudowoodo"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-215",
      "name": "Cyclizar"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-173",
      "name": "Pikachu"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000024",
  "title": "A walk in the woods",
  "description": "",
  "tags": [
    "forest",
    "crown zenith"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG26",
      "name": "Riolu"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG27",
      "name": "Swablu"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG28",
      "name": "Duskull"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG29",
      "name": "Bidoof"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG30",
      "name": "Pikachu"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG31",
      "name": "Turtwig"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG32",
      "name": "Paras"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG33",
      "name": "Poochyena"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG34",
      "name": "Mareep"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000012",
  "title": "Beach day",
  "description": "",
  "tags": [
    "beach",
    "summer"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10.5b-129",
      "name": "Dwebble"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5w-105",
      "name": "Oshawott"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-194",
      "name": "Misty's Lapras"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-170",
      "name": "Squirtle"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-207",
      "name": "Lana's Aid"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-226",
      "name": "Psyduck"
    },
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH182",
      "name": "Vaporeon VMAX"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-204",
      "name": "Marill"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-193",
      "name": "Misty's Psyduck"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000004",
  "title": "Cozy at home",
  "description": "",
  "tags": [
    "cozy",
    "home"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-589024",
      "name": "Bulbasaur"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571736",
      "name": "Dunsparce"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-222",
      "name": "Skwovet"
    },
    {
      "language": "en",
      "tcgdexId": "sv03-209",
      "name": "Lechonk"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-167",
      "name": "Litten"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-211",
      "name": "Raichu"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571454",
      "name": "Rockruff"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-196",
      "name": "Joltik"
    },
    {
      "language": "en",
      "tcgdexId": "swsh8-252",
      "name": "Sandaconda V"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000009",
  "title": "Deep sea",
  "description": "",
  "tags": [
    "water",
    "ocean"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH181",
      "name": "Vaporeon V"
    },
    {
      "language": "en",
      "tcgdexId": "swsh9-156",
      "name": "Lumineon V"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-192",
      "name": "Veluza"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-579450",
      "name": "Bruxish"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-200",
      "name": "Blastoise ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-603760",
      "name": "Kingdra"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-606039",
      "name": "Manaphy"
    },
    {
      "language": "en",
      "tcgdexId": "sv04.5-225",
      "name": "Palafin"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG39",
      "name": "Lumineon V"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000010",
  "title": "Flower garden",
  "description": "",
  "tags": [
    "flowers",
    "spring"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10.5b-092",
      "name": "Lilligant"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-280",
      "name": "Lillie's Clefairy ex"
    },
    {
      "language": "en",
      "tcgdexId": "svp-088",
      "name": "Pikachu"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-185",
      "name": "Shaymin"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG61",
      "name": "Gardenia's Vigor"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-091",
      "name": "Petilil"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-213",
      "name": "Swablu"
    },
    {
      "language": "en",
      "tcgdexId": "me01-186",
      "name": "Wally's Compassion"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-221",
      "name": "Starly"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000016",
  "title": "Hard at work",
  "description": "",
  "tags": [
    "work",
    "people"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv05-175",
      "name": "Mudsdale"
    },
    {
      "language": "en",
      "tcgdexId": "swsh7-205",
      "name": "Leafeon VMAX"
    },
    {
      "language": "en",
      "tcgdexId": "swsh7-182",
      "name": "Golurk V"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-208",
      "name": "Steelix"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-177",
      "name": "Machoke"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-183",
      "name": "Timburr"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-184",
      "name": "Lairon"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-174",
      "name": "Excadrill"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-187",
      "name": "Chansey"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000011",
  "title": "Harvest season",
  "description": "",
  "tags": [
    "farm",
    "autumn"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv03-209",
      "name": "Lechonk"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-185",
      "name": "Applin"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-221",
      "name": "Starly"
    },
    {
      "language": "en",
      "tcgdexId": "sv08-211",
      "name": "Appletun"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG24",
      "name": "Miltank"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-200",
      "name": "Dolliv"
    },
    {
      "language": "en",
      "tcgdexId": "sv09-170",
      "name": "Hop's Wooloo"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-164",
      "name": "Grotle"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5w-092",
      "name": "Sawsbuck"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000005",
  "title": "In full bloom",
  "description": "",
  "tags": [
    "flowers",
    "grass"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh10-161",
      "name": "Beedrill V"
    },
    {
      "language": "en",
      "tcgdexId": "svp-088",
      "name": "Pikachu"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-615002",
      "name": "Lillie's Clefairy ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-196",
      "name": "Sprigatito"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-198",
      "name": "Venusaur ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-636442",
      "name": "Servine"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-226",
      "name": "Maushold"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-167",
      "name": "Ivysaur"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-570638",
      "name": "Roserade"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000022",
  "title": "Into the dark",
  "description": "",
  "tags": [
    "dark",
    "forest"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-579448",
      "name": "Shiinotic"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-566032",
      "name": "Blitzle"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587724",
      "name": "Stunfisk"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-636702",
      "name": "Durant"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-567064",
      "name": "Ninetales"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-565824",
      "name": "Wimpod"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-567739",
      "name": "Palafin"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-636525",
      "name": "Excadrill ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-647180",
      "name": "Spiritomb"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000015",
  "title": "Into the green",
  "description": "",
  "tags": [
    "green",
    "color"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10.5b-118",
      "name": "Solosis"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-112",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5w-088",
      "name": "Swadloon"
    },
    {
      "language": "en",
      "tcgdexId": "me02-096",
      "name": "Nymble"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-172",
      "name": "Caterpie"
    },
    {
      "language": "en",
      "tcgdexId": "sv08-212",
      "name": "Slakoth"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-233",
      "name": "Maushold ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-166",
      "name": "Bulbasaur"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-167",
      "name": "Ivysaur"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000026",
  "title": "Land, sea and sky",
  "description": "",
  "tags": [
    "weather trio",
    "hoenn"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-709226",
      "name": "Legendary Summit"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-709227",
      "name": "Legendary Summit"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-709264",
      "name": "Mega Rayquaza ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-709233",
      "name": "Kyogre"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-709224",
      "name": "Legendary Marine Trench"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-709225",
      "name": "Legendary Marine Trench"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-709228",
      "name": "Legendary Lava Tube"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-709229",
      "name": "Legendary Lava Tube"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-709237",
      "name": "Groudon"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000008",
  "title": "Living room party",
  "description": "",
  "tags": [
    "cozy",
    "friends"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv01-211",
      "name": "Ralts"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-245",
      "name": "Gardevoir ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-212",
      "name": "Kirlia"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-193",
      "name": "Plusle"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-188",
      "name": "Eevee"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-194",
      "name": "Minun"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571454",
      "name": "Rockruff"
    },
    {
      "language": "en",
      "tcgdexId": "sv03-209",
      "name": "Lechonk"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-196",
      "name": "Joltik"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000013",
  "title": "Neon city",
  "description": "",
  "tags": [
    "neon",
    "night"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "svp-206",
      "name": "Marnie's Morpeko"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG21",
      "name": "Duraludon VMAX"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-200",
      "name": "Team Rocket's Murkrow"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-214",
      "name": "Porygon-Z"
    },
    {
      "language": "en",
      "tcgdexId": "sv06.5-094",
      "name": "Cassiopeia"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-244",
      "name": "Miraidon ex"
    },
    {
      "language": "en",
      "tcgdexId": "me02-103",
      "name": "Toxtricity"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-267",
      "name": "Giacomo"
    },
    {
      "language": "en",
      "tcgdexId": "svp-203",
      "name": "Team Rocket's Wobbuffet"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000018",
  "title": "Neon Mewtwo",
  "description": "",
  "tags": [
    "mewtwo",
    "v-union"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "me01-181",
      "name": "Mega Latias ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-229",
      "name": "Team Rocket's Moltres ex"
    },
    {
      "language": "en",
      "tcgdexId": "swsh8-269",
      "name": "Mew VMAX"
    },
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH159",
      "name": "Mewtwo V-UNION"
    },
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH160",
      "name": "Mewtwo V-UNION"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG21",
      "name": "Duraludon VMAX"
    },
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH161",
      "name": "Mewtwo V-UNION"
    },
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH162",
      "name": "Mewtwo V-UNION"
    },
    {
      "language": "en",
      "tcgdexId": "swsh9tg-TG23",
      "name": "Umbreon VMAX"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000021",
  "title": "Northern lights",
  "description": "",
  "tags": [
    "aurora",
    "winter"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh6-195",
      "name": "Melony"
    },
    {
      "language": "en",
      "tcgdexId": "me02-097",
      "name": "Dewgong"
    },
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH227",
      "name": "Blanche"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG38",
      "name": "Suicune V"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG07",
      "name": "Keldeo"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-144",
      "name": "Cobalion"
    },
    {
      "language": "en",
      "tcgdexId": "svp-065",
      "name": "Scream Tail"
    },
    {
      "language": "en",
      "tcgdexId": "swsh10tg-TG18",
      "name": "Shadow Rider Calyrex VMAX"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-187",
      "name": "Iron Moth"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000020",
  "title": "Open meadow",
  "description": "",
  "tags": [
    "meadow",
    "outdoors"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG13",
      "name": "Serperior V"
    },
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH204",
      "name": "Arceus V"
    },
    {
      "language": "en",
      "tcgdexId": "swshp-SWSH180",
      "name": "Flareon VMAX"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG12",
      "name": "Kricketune V"
    },
    {
      "language": "en",
      "tcgdexId": "sv09-170",
      "name": "Hop's Wooloo"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571735",
      "name": "Ditto"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-168",
      "name": "Pinsir"
    },
    {
      "language": "en",
      "tcgdexId": "sv08-208",
      "name": "Alolan Dugtrio"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571718",
      "name": "Electivire"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000007",
  "title": "Pretty in pink",
  "description": "",
  "tags": [
    "pink",
    "color"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "me02.5-236",
      "name": "Slurpuff"
    },
    {
      "language": "en",
      "tcgdexId": "bw11-RC23",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "sv07-152",
      "name": "Milcery"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-182",
      "name": "Minccino"
    },
    {
      "language": "en",
      "tcgdexId": "svp-053",
      "name": "Mew ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-183",
      "name": "Cinccino"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-216",
      "name": "Tinkatink"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-193",
      "name": "Mew ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-180",
      "name": "Enamorus"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000017",
  "title": "Red sky",
  "description": "",
  "tags": [
    "red",
    "color"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "me02.5-243",
      "name": "Mightyena"
    },
    {
      "language": "en",
      "tcgdexId": "sv06.5-073",
      "name": "Fezandipiti"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5w-145",
      "name": "Mandibuzz"
    },
    {
      "language": "en",
      "tcgdexId": "sv03-205",
      "name": "Scizor"
    },
    {
      "language": "en",
      "tcgdexId": "sv08.5-168",
      "name": "Bloodmoon Ursaluna ex"
    },
    {
      "language": "en",
      "tcgdexId": "svp-098",
      "name": "Iron Thorns"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571730",
      "name": "Thievul"
    },
    {
      "language": "en",
      "tcgdexId": "svp-097",
      "name": "Flutter Mane"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-218",
      "name": "Paldean Tauros"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000023",
  "title": "Rivers and falls",
  "description": "",
  "tags": [
    "water",
    "nature"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh5-146",
      "name": "Empoleon V"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-570643",
      "name": "Hoothoot"
    },
    {
      "language": "en",
      "tcgdexId": "swsh5-153",
      "name": "Rapid Strike Urshifu V"
    },
    {
      "language": "en",
      "tcgdexId": "sv06.5-077",
      "name": "Fraxure"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587698",
      "name": "Milotic ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571441",
      "name": "Vaporeon"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-173",
      "name": "Relicanth"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587689",
      "name": "Feebas"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-579450",
      "name": "Bruxish"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000019",
  "title": "Snow day",
  "description": "",
  "tags": [
    "snow",
    "winter"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10.5w-111",
      "name": "Vanillite"
    },
    {
      "language": "en",
      "tcgdexId": "me02-098",
      "name": "Piplup"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-188",
      "name": "Snorunt"
    },
    {
      "language": "en",
      "tcgdexId": "swsh7-175",
      "name": "Glaceon V"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG03",
      "name": "Magmortar"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-178",
      "name": "Metagross"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-110",
      "name": "Beartic"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-111",
      "name": "Cryogonal"
    },
    {
      "language": "en",
      "tcgdexId": "sv09-161",
      "name": "Articuno"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000003",
  "title": "Team Rocket after dark",
  "description": "",
  "tags": [
    "team rocket",
    "night"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv04-216",
      "name": "Iron Jugulis"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-629066",
      "name": "Team Rocket's Mewtwo ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-229",
      "name": "Team Rocket's Moltres ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-629050",
      "name": "Team Rocket's Meowth"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-204",
      "name": "Giovanni's Charisma"
    },
    {
      "language": "en",
      "tcgdexId": "sv06.5-078",
      "name": "Persian"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-636526",
      "name": "Genesect ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-636481",
      "name": "Beheeyem"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-213",
      "name": "Gothorita"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000025",
  "title": "Under construction",
  "description": "",
  "tags": [
    "work",
    "city"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10.5b-125",
      "name": "Timburr"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-126",
      "name": "Gurdurr"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-127",
      "name": "Conkeldurr"
    },
    {
      "language": "en",
      "tcgdexId": "me04-094",
      "name": "Metang"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-178",
      "name": "Metagross"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-208",
      "name": "Steelix"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-174",
      "name": "Excadrill"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-239",
      "name": "Team Rocket's Dugtrio"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-177",
      "name": "Machoke"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000014",
  "title": "Under the stars",
  "description": "",
  "tags": [
    "night sky",
    "stars"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571717",
      "name": "Keldeo"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571727",
      "name": "Solrock"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-187",
      "name": "Iron Moth"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571722",
      "name": "Lunatone"
    },
    {
      "language": "en",
      "tcgdexId": "sv03-198",
      "name": "Gloom"
    },
    {
      "language": "en",
      "tcgdexId": "svp-065",
      "name": "Scream Tail"
    },
    {
      "language": "en",
      "tcgdexId": "sv07-144",
      "name": "Ledian"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-185",
      "name": "Toedscruel"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-248",
      "name": "Iron Treads ex"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000002",
  "title": "Up in the sky",
  "description": "",
  "tags": [
    "flying",
    "sky"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-579449",
      "name": "Castform Sunny Form"
    },
    {
      "language": "en",
      "tcgdexId": "swsh7-192",
      "name": "Dragonite V"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571723",
      "name": "Deoxys"
    },
    {
      "language": "en",
      "tcgdexId": "swsh11-180",
      "name": "Aerodactyl V"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-202",
      "name": "Zapdos ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-253",
      "name": "Altaria ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv03-225",
      "name": "Pidgeot ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-605342",
      "name": "Latias"
    },
    {
      "language": "en",
      "tcgdexId": "swsh10-177",
      "name": "Origin Forme Dialga V"
    }
  ]
}$page$::jsonb);
end $do$;
