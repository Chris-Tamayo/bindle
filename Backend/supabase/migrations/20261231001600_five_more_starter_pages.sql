-- Five more four-pocket starter pages, designed by Chris, who approved them on 2026-12-23.
-- Starter pages, written by Backend/scripts/starter-pages.py. To take one down:
-- update public.pages set visibility = 'private' where id = '<id>';
-- A database with no catalog yet (tests, a new install) skips them.
do $do$ begin
  if not exists (select 1 from public.cards) then return; end if;
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000057",
  "title": "Black light",
  "description": "",
  "tags": [
    "dark",
    "color"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "swsh12.5gg-GG39",
      "name": "Lumineon V"
    },
    {
      "language": "en",
      "tcgdexId": "me04-091",
      "name": "Xerneas"
    },
    {
      "language": "en",
      "tcgdexId": "30th-155",
      "name": "Jirachi ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv02-203",
      "name": "Magikarp"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000054",
  "title": "Doodle days",
  "description": "",
  "tags": [
    "cute",
    "green"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv04.5-232",
      "name": "Mew ex"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-184",
      "name": "Drampa"
    },
    {
      "language": "en",
      "tcgdexId": "sv08-207",
      "name": "Clobbopus"
    },
    {
      "language": "en",
      "tcgdexId": "sv10.5b-118",
      "name": "Solosis"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000058",
  "title": "Dream sky",
  "description": "",
  "tags": [
    "stars",
    "night sky"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-674405",
      "name": "Clefairy"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-566928",
      "name": "Minior"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-571717",
      "name": "Keldeo"
    },
    {
      "language": "ja",
      "tcgdexId": "tcgplayer-567067",
      "name": "Cleffa"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000056",
  "title": "Life with Gardevoir",
  "description": "",
  "tags": [
    "gardevoir",
    "family"
  ],
  "layout": "pocket4",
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
      "tcgdexId": "sv04.5-233",
      "name": "Gardevoir ex"
    }
  ]
}$page$::jsonb);
  perform public.publish_starter_page($page${
  "id": "5b1de000-0000-4000-8000-000000000055",
  "title": "Party time",
  "description": "",
  "tags": [
    "pink",
    "cute"
  ],
  "layout": "pocket4",
  "cards": [
    {
      "language": "en",
      "tcgdexId": "sv05-182",
      "name": "Minccino"
    },
    {
      "language": "en",
      "tcgdexId": "sv05-183",
      "name": "Cinccino"
    },
    {
      "language": "en",
      "tcgdexId": "bw11-RC23",
      "name": "Emolga"
    },
    {
      "language": "en",
      "tcgdexId": "bw11-RC25",
      "name": "Meloetta-EX"
    }
  ]
}$page$::jsonb);
end $do$;
