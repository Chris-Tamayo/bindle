-- Nineteen more starter pages, designed by Chris, who approved them on 2026-12-23.
-- Starter pages, written by Backend/scripts/starter-pages.py. To take one down:
-- update public.pages set visibility = 'private' where id = '<id>';
-- A database with no catalog yet (tests, a new install) skips them.
do $do$ begin
  if not exists (select 1 from public.cards) then return; end if;
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000059",
  "title": "All about Emolga",
  "description": "",
  "tags": [
    "emolga",
    "yellow"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh12-054",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-069",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5-047",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-029",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "bw11-RC23",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-112",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "bw3-37",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "bw11-49",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "bw6-45",
      "name": "Emolga"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000064",
  "title": "Blue and Eevee",
  "description": "",
  "tags": [
    "eevee",
    "trainers"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh9tg-TG11",
      "name": "Eevee"
    },
    {
      "language": "en",
      "tcgdexId": "swsh9tg-TG02",
      "name": "Vaporeon"
    },
    {
      "language": "en",
      "tcgdexId": "swsh9tg-TG01",
      "name": "Flareon"
    },
    {
      "language": "en",
      "tcgdexId": "swsh9tg-TG04",
      "name": "Jolteon"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000075",
  "title": "Brock's gym",
  "description": "",
  "tags": [
    "brock",
    "vintage"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "gym1-98",
      "name": "Brock"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-106",
      "name": "Brock's Training Method"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-101",
      "name": "Brock's Protection"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-115",
      "name": "Pewter City Gym"
    },
    {
      "language": "en",
      "tcgdexId": "xy12-107",
      "name": "Brock's Grit"
    },
    {
      "language": "en",
      "tcgdexId": "xyp-XY203",
      "name": "Gym Badge"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-69",
      "name": "Brock's Onix"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-72",
      "name": "Brock's Sandshrew"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-66",
      "name": "Brock's Geodude"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000060",
  "title": "Eevee evolutions",
  "description": "",
  "tags": [
    "eevee",
    "color"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "svp-167",
      "name": "Flareon"
    },
    {
      "language": "en",
      "tcgdexId": "svp-168",
      "name": "Vaporeon"
    },
    {
      "language": "en",
      "tcgdexId": "svp-169",
      "name": "Jolteon"
    },
    {
      "language": "en",
      "tcgdexId": "sv08.5-033",
      "name": "Espeon"
    },
    {
      "language": "en",
      "tcgdexId": "sv08.5-074",
      "name": "Eevee"
    },
    {
      "language": "en",
      "tcgdexId": "sv08.5-059",
      "name": "Umbreon"
    },
    {
      "language": "en",
      "tcgdexId": "svp-170",
      "name": "Leafeon"
    },
    {
      "language": "en",
      "tcgdexId": "svp-171",
      "name": "Glaceon"
    },
    {
      "language": "en",
      "tcgdexId": "svp-172",
      "name": "Sylveon"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000073",
  "title": "Eevee in ink",
  "description": "",
  "tags": [
    "eevee",
    "line art"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587821",
      "name": "Vaporeon"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587822",
      "name": "Jolteon"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587823",
      "name": "Flareon"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587824",
      "name": "Espeon"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587820",
      "name": "Eevee"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587825",
      "name": "Umbreon"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587826",
      "name": "Leafeon"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587827",
      "name": "Glaceon"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587828",
      "name": "Sylveon"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000066",
  "title": "Family time",
  "description": "",
  "tags": [
    "home",
    "cozy"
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
      "tcgdexId": "sv01-212",
      "name": "Kirlia"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-245",
      "name": "Gardevoir ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-188",
      "name": "Eevee"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-193",
      "name": "Plusle"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-194",
      "name": "Minun"
    },
    {
      "language": "en",
      "tcgdexId": "me02-099",
      "name": "Yamper"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5w-154",
      "name": "Lillipup"
    },
    {
      "language": "en",
      "tcgdexId": "me01-154",
      "name": "Stufful"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000072",
  "title": "Fresh from the bakery",
  "description": "",
  "tags": [
    "fidough",
    "bakery"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv07-066",
      "name": "Fidough"
    },
    {
      "language": "en",
      "tcgdexId": "sv04.5-038",
      "name": "Fidough"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-098",
      "name": "Fidough"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-213",
      "name": "Fidough"
    },
    {
      "language": "en",
      "tcgdexId": "sv07-169",
      "name": "Dachsbun ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv07-067",
      "name": "Dachsbun ex"
    },
    {
      "language": "en",
      "tcgdexId": "svp-069",
      "name": "Fidough"
    },
    {
      "language": "en",
      "tcgdexId": "sv04.5-161",
      "name": "Dachsbun"
    },
    {
      "language": "en",
      "tcgdexId": "sv04.5-039",
      "name": "Dachsbun"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000071",
  "title": "Johto throwback",
  "description": "",
  "tags": [
    "starters",
    "vintage"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "neo1-53",
      "name": "Chikorita"
    },
    {
      "language": "en",
      "tcgdexId": "neo1-29",
      "name": "Bayleef"
    },
    {
      "language": "en",
      "tcgdexId": "neo1-11",
      "name": "Meganium"
    },
    {
      "language": "en",
      "tcgdexId": "neo4-61",
      "name": "Cyndaquil"
    },
    {
      "language": "en",
      "tcgdexId": "neo4-39",
      "name": "Dark Quilava"
    },
    {
      "language": "en",
      "tcgdexId": "neo4-10",
      "name": "Dark Typhlosion"
    },
    {
      "language": "en",
      "tcgdexId": "neo4-85",
      "name": "Totodile"
    },
    {
      "language": "en",
      "tcgdexId": "neo4-32",
      "name": "Dark Croconaw"
    },
    {
      "language": "en",
      "tcgdexId": "neo4-5",
      "name": "Dark Feraligatr"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000069",
  "title": "Kanto starters",
  "description": "",
  "tags": [
    "starters",
    "kanto"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv03.5-166",
      "name": "Bulbasaur"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-199",
      "name": "Charizard ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-170",
      "name": "Squirtle"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-167",
      "name": "Ivysaur"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-169",
      "name": "Charmeleon"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-171",
      "name": "Wartortle"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-198",
      "name": "Venusaur ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-168",
      "name": "Charmander"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-200",
      "name": "Blastoise ex"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000070",
  "title": "Kanto throwback",
  "description": "",
  "tags": [
    "starters",
    "vintage"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "gym2-39",
      "name": "Erika's Bulbasaur"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-41",
      "name": "Erika's Ivysaur"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-4",
      "name": "Erika's Venusaur"
    },
    {
      "language": "en",
      "tcgdexId": "base5-50",
      "name": "Charmander"
    },
    {
      "language": "en",
      "tcgdexId": "base5-32",
      "name": "Dark Charmeleon"
    },
    {
      "language": "en",
      "tcgdexId": "base5-4",
      "name": "Dark Charizard"
    },
    {
      "language": "en",
      "tcgdexId": "base5-68",
      "name": "Squirtle"
    },
    {
      "language": "en",
      "tcgdexId": "base5-46",
      "name": "Dark Wartortle"
    },
    {
      "language": "en",
      "tcgdexId": "base5-3",
      "name": "Dark Blastoise"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000077",
  "title": "Lt. Surge's gym",
  "description": "",
  "tags": [
    "lt. surge",
    "vintage"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "gym1-118",
      "name": "Secret Mission"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-84",
      "name": "Lt. Surge's Pikachu"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-6",
      "name": "Lt. Surge's Electabuzz"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-101",
      "name": "Lt. Surge"
    },
    {
      "language": "en",
      "tcgdexId": "me01-170",
      "name": "Lt. Surge's Bargain"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-80",
      "name": "Lt. Surge's Magnemite"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-112",
      "name": "Lt. Surge's Treaty"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-107",
      "name": "Lt. Surge's Secret Plan"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-120",
      "name": "Vermilion City Gym"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000061",
  "title": "Mega attack",
  "description": "",
  "tags": [
    "mega",
    "color"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "me02.5-268",
      "name": "Mega Hawlucha ex"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-269",
      "name": "Mega Gengar ex"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-265",
      "name": "Mega Froslass ex"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-271",
      "name": "Mega Dragonite ex"
    },
    {
      "language": "en",
      "tcgdexId": "mep-023",
      "name": "Mega Charizard X ex"
    },
    {
      "language": "en",
      "tcgdexId": "mep-033",
      "name": "Mega Lucario ex"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-270",
      "name": "Mega Scrafty ex"
    },
    {
      "language": "en",
      "tcgdexId": "mep-032",
      "name": "Mega Gardevoir ex"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-267",
      "name": "Mega Diancie ex"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000074",
  "title": "Misty's gym",
  "description": "",
  "tags": [
    "misty",
    "vintage"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "gym1-85",
      "name": "Misty's Goldeen"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-114",
      "name": "Misty's Wrath"
    },
    {
      "language": "en",
      "tcgdexId": "xy12-80",
      "name": "Misty's Determination"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-123",
      "name": "Misty's Duel"
    },
    {
      "language": "en",
      "tcgdexId": "xy12-108",
      "name": "Misty's Determination"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-56",
      "name": "Misty's Starmie"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-89",
      "name": "Misty's Poliwag"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-118",
      "name": "Misty's Tears"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-108",
      "name": "Misty's Wish"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000076",
  "title": "Sabrina's gym",
  "description": "",
  "tags": [
    "sabrina",
    "vintage"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "gym1-125",
      "name": "Sabrina's Gaze"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-20",
      "name": "Sabrina"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-121",
      "name": "Sabrina's Psychic Control"
    },
    {
      "language": "en",
      "tcgdexId": "gym1-117",
      "name": "Sabrina's ESP"
    },
    {
      "language": "en",
      "tcgdexId": "sm9-181",
      "name": "Sabrina’s Suggestion"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-16",
      "name": "Sabrina's Alakazam"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-122",
      "name": "Saffron City Gym"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-56",
      "name": "Sabrina's Hypno"
    },
    {
      "language": "en",
      "tcgdexId": "gym2-58",
      "name": "Sabrina's Kadabra"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000067",
  "title": "Slow morning",
  "description": "",
  "tags": [
    "home",
    "cozy"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "svp-044",
      "name": "Charmander"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-167",
      "name": "Litten"
    },
    {
      "language": "en",
      "tcgdexId": "sv07-143",
      "name": "Bulbasaur"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-213",
      "name": "Fidough"
    },
    {
      "language": "en",
      "tcgdexId": "svp-173",
      "name": "Eevee"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-180",
      "name": "Lickitung"
    },
    {
      "language": "en",
      "tcgdexId": "me03-095",
      "name": "Espurr"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-196",
      "name": "Joltik"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG07",
      "name": "Rockruff"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000062",
  "title": "Snow friends",
  "description": "",
  "tags": [
    "snow",
    "blue"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv08-199",
      "name": "Spheal"
    },
    {
      "language": "en",
      "tcgdexId": "sm12-49",
      "name": "Spheal"
    },
    {
      "language": "en",
      "tcgdexId": "sv08-043",
      "name": "Spheal"
    },
    {
      "language": "en",
      "tcgdexId": "me02-027",
      "name": "Piplup"
    },
    {
      "language": "en",
      "tcgdexId": "swsh9-035",
      "name": "Piplup"
    },
    {
      "language": "en",
      "tcgdexId": "me02-098",
      "name": "Piplup"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-051",
      "name": "Snorunt"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-188",
      "name": "Snorunt"
    },
    {
      "language": "en",
      "tcgdexId": "g1-RC7",
      "name": "Snorunt"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000065",
  "title": "Team Rocket on the job",
  "description": "",
  "tags": [
    "team rocket",
    "dark"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10-199",
      "name": "Team Rocket's Weezing"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-191",
      "name": "Team Rocket's Houndoom"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-198",
      "name": "Team Rocket's Orbeetle"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-238",
      "name": "Team Rocket's Mimikyu"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-238",
      "name": "Team Rocket's Giovanni"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-202",
      "name": "Team Rocket's Raticate"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-239",
      "name": "Team Rocket's Dugtrio"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-200",
      "name": "Team Rocket's Murkrow"
    },
    {
      "language": "en",
      "tcgdexId": "svp-203",
      "name": "Team Rocket's Wobbuffet"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000063",
  "title": "Trainers and partners",
  "description": "",
  "tags": [
    "trainers",
    "color"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG01",
      "name": "Braixen"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG11",
      "name": "Altaria"
    },
    {
      "language": "en",
      "tcgdexId": "swsh11tg-TG08",
      "name": "Hisuian Arcanine"
    },
    {
      "language": "en",
      "tcgdexId": "swsh11tg-TG09",
      "name": "Spiritomb"
    },
    {
      "language": "en",
      "tcgdexId": "swsh11tg-TG11",
      "name": "Castform"
    },
    {
      "language": "en",
      "tcgdexId": "swsh10tg-TG03",
      "name": "Kingdra"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG02",
      "name": "Milotic"
    },
    {
      "language": "en",
      "tcgdexId": "swsh10tg-TG09",
      "name": "Mightyena"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG03",
      "name": "Flaaffy"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000068",
  "title": "Water and moonlight",
  "description": "",
  "tags": [
    "water",
    "blue"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10.5w-110",
      "name": "Swanna"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5w-126",
      "name": "Frillish"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5w-106",
      "name": "Dewott"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5w-105",
      "name": "Oshawott"
    }
  ]
}$page$::jsonb);
end $do$;
