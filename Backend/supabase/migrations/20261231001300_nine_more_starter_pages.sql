-- Nine more starter pages, designed by Chris, who approved them on 2026-12-23.
-- Starter pages, written by Backend/scripts/starter-pages.py. To take one down:
-- update public.pages set visibility = 'private' where id = '<id>';
-- A database with no catalog yet (tests, a new install) skips them.
do $do$ begin
  if not exists (select 1 from public.cards) then return; end if;
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000034",
  "title": "All pink",
  "description": "",
  "tags": [
    "pink",
    "color"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "svp-053",
      "name": "Mew ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-193",
      "name": "Mew ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-665915",
      "name": "Fezandipiti ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-201",
      "name": "Blissey ex"
    },
    {
      "language": "en",
      "tcgdexId": "swsh6-183",
      "name": "Blissey V"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-568111",
      "name": "Blissey ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv07-152",
      "name": "Milcery"
    },
    {
      "language": "en",
      "tcgdexId": "bw11-RC23",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "me02-105",
      "name": "Wigglytuff"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000031",
  "title": "Art museum",
  "description": "",
  "tags": [
    "pikachu",
    "art"
  ],
  "layout": "pocket12",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-598364",
      "name": "Eevee"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-598367",
      "name": "Rowlet"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-598363",
      "name": "Psyduck"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-597410",
      "name": "Pikachu"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-602180",
      "name": "Charizard EX"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-601995",
      "name": "Pikachu"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-602055",
      "name": "Pretend Magikarp Pikachu"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-602112",
      "name": "Poncho-wearing Pikachu"
    },
    {
      "language": "en",
      "tcgdexId": "svp-085",
      "name": "Pikachu with Grey Felt Hat"
    },
    {
      "language": "en",
      "tcgdexId": "svp-085",
      "name": "Pikachu with Grey Felt Hat"
    },
    {
      "language": "en",
      "tcgdexId": "svp-085",
      "name": "Pikachu with Grey Felt Hat"
    },
    {
      "language": "en",
      "tcgdexId": "svp-085",
      "name": "Pikachu with Grey Felt Hat"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000029",
  "title": "Garden safari",
  "description": "",
  "tags": [
    "garden",
    "green"
  ],
  "layout": "pocket16",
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
      "language": "ja",
      "tcgdexId": "tcgplayer-565943",
      "name": "Maushold"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-168",
      "name": "Pinsir"
    },
    {
      "language": "en",
      "tcgdexId": "svp-051",
      "name": "Snorlax"
    },
    {
      "language": "en",
      "tcgdexId": "sv01-247",
      "name": "Koraidon ex"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-567966",
      "name": "Meditite"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-579457",
      "name": "Appletun"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-172",
      "name": "Caterpie"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-174",
      "name": "Nidoking"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-579456",
      "name": "Flapple"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-178",
      "name": "Tangela"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-185",
      "name": "Applin"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-587687",
      "name": "Vivillon"
    },
    {
      "language": "en",
      "tcgdexId": "sv06-177",
      "name": "Heliolisk"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000028",
  "title": "Jungle hideaway",
  "description": "",
  "tags": [
    "jungle",
    "green"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv07-153",
      "name": "Meditite"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-088",
      "name": "Servine"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-101",
      "name": "Panpour"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-164",
      "name": "Grotle"
    },
    {
      "language": "en",
      "tcgdexId": "sv03.5-175",
      "name": "Psyduck"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5w-095",
      "name": "Virizion"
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
    },
    {
      "language": "en",
      "tcgdexId": "sv04.5-236",
      "name": "Clive"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000030",
  "title": "Legendary lands",
  "description": "",
  "tags": [
    "hoenn",
    "stadium"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "me06-096",
      "name": "Legendary Summit"
    },
    {
      "language": "en",
      "tcgdexId": "me06-138",
      "name": "Mega Rayquaza ex"
    },
    {
      "language": "en",
      "tcgdexId": "me06-097",
      "name": "Legendary Summit"
    },
    {
      "language": "en",
      "tcgdexId": "me06-098",
      "name": "Legendary Trench"
    },
    {
      "language": "en",
      "tcgdexId": "mep-117",
      "name": "Kyogre"
    },
    {
      "language": "en",
      "tcgdexId": "me06-099",
      "name": "Legendary Trench"
    },
    {
      "language": "en",
      "tcgdexId": "me06-094",
      "name": "Legendary Pyroduct"
    },
    {
      "language": "en",
      "tcgdexId": "me06-111",
      "name": "Groudon"
    },
    {
      "language": "en",
      "tcgdexId": "me06-095",
      "name": "Legendary Pyroduct"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000027",
  "title": "Meteor shower",
  "description": "",
  "tags": [
    "stars",
    "night sky"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv04-201",
      "name": "Minior"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-201",
      "name": "Minior"
    },
    {
      "language": "en",
      "tcgdexId": "xyp-XY67a",
      "name": "Jirachi"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-201",
      "name": "Minior"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-201",
      "name": "Minior"
    },
    {
      "language": "en",
      "tcgdexId": "sv04-201",
      "name": "Minior"
    },
    {
      "language": "en",
      "tcgdexId": "me01-143",
      "name": "Helioptile"
    },
    {
      "language": "en",
      "tcgdexId": "me01-143",
      "name": "Helioptile"
    },
    {
      "language": "en",
      "tcgdexId": "me01-143",
      "name": "Helioptile"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000033",
  "title": "Paldea starters",
  "description": "",
  "tags": [
    "starters",
    "paldea"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv02-196",
      "name": "Sprigatito"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-197",
      "name": "Floragato"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-256",
      "name": "Meowscarada ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-201",
      "name": "Fuecoco"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-202",
      "name": "Crocalor"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-258",
      "name": "Skeledirge ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-206",
      "name": "Quaxly"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-207",
      "name": "Quaxwell"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-260",
      "name": "Quaquaval ex"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000035",
  "title": "Spring meadow",
  "description": "",
  "tags": [
    "spring",
    "flowers"
  ],
  "layout": "pocket9",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv10-185",
      "name": "Shaymin"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-112",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-197",
      "name": "Floragato"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-636708",
      "name": "Stoutland"
    },
    {
      "language": "en",
      "tcgdexId": "sv09-184",
      "name": "Lillie's Clefairy ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-118",
      "name": "Solosis"
    },
    {
      "language": "en",
      "tcgdexId": "me02.5-254",
      "name": "Anthea & Concordia"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-636445",
      "name": "Petilil"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-568198",
      "name": "Sprigatito"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000032",
  "title": "Starters and professors",
  "description": "",
  "tags": [
    "starters",
    "30th anniversary"
  ],
  "layout": "pocket12",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "mep-037",
      "name": "Bulbasaur"
    },
    {
      "language": "en",
      "tcgdexId": "mep-038",
      "name": "Charmander"
    },
    {
      "language": "en",
      "tcgdexId": "mep-039",
      "name": "Squirtle"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-575010",
      "name": "Professor Oak's Setup"
    },
    {
      "language": "en",
      "tcgdexId": "mep-046",
      "name": "Chikorita"
    },
    {
      "language": "en",
      "tcgdexId": "mep-047",
      "name": "Cyndaquil"
    },
    {
      "language": "en",
      "tcgdexId": "mep-048",
      "name": "Totodile"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-572981",
      "name": "Professor Elm's Lecture"
    },
    {
      "language": "en",
      "tcgdexId": "mep-055",
      "name": "Treecko"
    },
    {
      "language": "en",
      "tcgdexId": "mep-056",
      "name": "Torchic"
    },
    {
      "language": "en",
      "tcgdexId": "mep-057",
      "name": "Mudkip"
    },
    {
      "language": "en",
      "tcgdexId": "xy5-159",
      "name": "Professor Birch's Observations"
    }
  ]
}$page$::jsonb);
end $do$;
