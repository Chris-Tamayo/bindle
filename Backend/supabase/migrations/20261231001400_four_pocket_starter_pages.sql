-- Eighteen four-pocket starter pages, designed by Chris, who approved them on 2026-12-23.
-- Starter pages, written by Backend/scripts/starter-pages.py. To take one down:
-- update public.pages set visibility = 'private' where id = '<id>';
-- A database with no catalog yet (tests, a new install) skips them.
do $do$ begin
  if not exists (select 1 from public.cards) then return; end if;
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000041",
  "title": "Acerola and Mimikyu",
  "description": "",
  "tags": [
    "mimikyu",
    "acerola"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571485",
      "name": "Mimikyu V"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-574906",
      "name": "Mimikyu"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571486",
      "name": "Mimikyu VMAX"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-647237",
      "name": "Acerola's Mischief"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000040",
  "title": "Apple orchard",
  "description": "",
  "tags": [
    "apples",
    "applin family"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-568093",
      "name": "Dipplin"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-579456",
      "name": "Flapple"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-567982",
      "name": "Hydrapple ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-579457",
      "name": "Appletun"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000047",
  "title": "Bulbasaur garden",
  "description": "",
  "tags": [
    "bulbasaur",
    "flowers"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv03.5-166",
      "name": "Bulbasaur"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-167",
      "name": "Ivysaur"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-198",
      "name": "Venusaur ex"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG61",
      "name": "Gardenia's Vigor"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000049",
  "title": "By the shore",
  "description": "",
  "tags": [
    "beach",
    "water"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10.5b-129",
      "name": "Dwebble"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-226",
      "name": "Psyduck"
    },
    {
      "language": "en",
      "tcgdexId": "me05-088",
      "name": "Primarina"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-170",
      "name": "Squirtle"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000046",
  "title": "Clear waters",
  "description": "",
  "tags": [
    "water",
    "blue"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv06-175",
      "name": "Phione"
    },
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG06",
      "name": "Manaphy"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-695065",
      "name": "Goldeen"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-181",
      "name": "Dragonair"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000039",
  "title": "Eevee and friends",
  "description": "",
  "tags": [
    "eevee"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv08.5-144",
      "name": "Leafeon ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv08.5-156",
      "name": "Sylveon ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv08.5-161",
      "name": "Umbreon ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv08.5-167",
      "name": "Eevee ex"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000036",
  "title": "Embers",
  "description": "",
  "tags": [
    "fire",
    "red"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-567064",
      "name": "Ninetales"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-568098",
      "name": "Fezandipiti"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-565954",
      "name": "Chi-Yu ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587688",
      "name": "Ceruledge"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000051",
  "title": "Four seasons",
  "description": "",
  "tags": [
    "seasons",
    "color"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10.5w-167",
      "name": "Keldeo ex"
    },
    {
      "language": "en",
      "tcgdexId": "30th-153",
      "name": "Sylveon ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-165",
      "name": "Deerling"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-166",
      "name": "Sawsbuck"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000053",
  "title": "Fuecoco goes shopping",
  "description": "",
  "tags": [
    "fuecoco",
    "paldea"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-568201",
      "name": "Fuecoco"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-568202",
      "name": "Crocalor"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-568220",
      "name": "Skeledirge ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587758",
      "name": "Pikachu"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000037",
  "title": "Galar gym leaders",
  "description": "",
  "tags": [
    "trainers",
    "galar"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh12tg-TG27",
      "name": "Raihan"
    },
    {
      "language": "en",
      "tcgdexId": "swsh10tg-TG25",
      "name": "Bea"
    },
    {
      "language": "en",
      "tcgdexId": "swsh10tg-TG24",
      "name": "Allister"
    },
    {
      "language": "en",
      "tcgdexId": "swsh10tg-TG28",
      "name": "Piers"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000042",
  "title": "Ghosts on the street",
  "description": "",
  "tags": [
    "ghosts",
    "night"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv06.5-068",
      "name": "Duskull"
    },
    {
      "language": "en",
      "tcgdexId": "sv06.5-069",
      "name": "Dusclops"
    },
    {
      "language": "en",
      "tcgdexId": "sv08.5-147",
      "name": "Ceruledge ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-570639",
      "name": "Chandelure"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000048",
  "title": "Golden fields",
  "description": "",
  "tags": [
    "fields",
    "gold"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv08-205",
      "name": "Phanpy"
    },
    {
      "language": "en",
      "tcgdexId": "sv10-189",
      "name": "Rapidash"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-175",
      "name": "Mudsdale"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-164",
      "name": "Grotle"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000043",
  "title": "Haunted purple",
  "description": "",
  "tags": [
    "ghosts",
    "purple"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv06.5-070",
      "name": "Dusknoir"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-233",
      "name": "Misdreavus"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-237",
      "name": "Hop's Trevenant"
    },
    {
      "language": "en",
      "tcgdexId": "30th-154",
      "name": "Gengar ex"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000050",
  "title": "Red rock canyon",
  "description": "",
  "tags": [
    "desert",
    "red"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv03.5-168",
      "name": "Charmander"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-217",
      "name": "Klawf"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-130",
      "name": "Crustle"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-169",
      "name": "Charmeleon"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000044",
  "title": "Sinnoh starters",
  "description": "",
  "tags": [
    "starters",
    "30th anniversary"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "mep-042",
      "name": "Piplup"
    },
    {
      "language": "en",
      "tcgdexId": "mep-041",
      "name": "Chimchar"
    },
    {
      "language": "en",
      "tcgdexId": "mep-040",
      "name": "Turtwig"
    },
    {
      "language": "en",
      "tcgdexId": "sm12-233",
      "name": "Professor Oak’s Setup"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000038",
  "title": "Starry night",
  "description": "",
  "tags": [
    "stars",
    "night sky"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-566928",
      "name": "Minior"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571761",
      "name": "Deoxys VSTAR"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-567958",
      "name": "Ledian"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-567067",
      "name": "Cleffa"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000045",
  "title": "Sunset skies",
  "description": "",
  "tags": [
    "sunset",
    "pink"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "svp-053",
      "name": "Mew ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv06.5-073",
      "name": "Fezandipiti"
    },
    {
      "language": "en",
      "tcgdexId": "sv08-204",
      "name": "Mesprit"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-573699",
      "name": "Marshadow & Machamp GX"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000052",
  "title": "Winter park",
  "description": "",
  "tags": [
    "winter",
    "snow"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "me03-089",
      "name": "Spewpa"
    },
    {
      "language": "en",
      "tcgdexId": "swsh7-175",
      "name": "Glaceon V"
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
    }
  ]
}$page$::jsonb);
end $do$;
