#!/usr/bin/env python3
"""Checks starter page files against the live catalog and writes the migration
that publishes them. See Backend/catalog/starter-pages/README.md.

  starter-pages.py check underwater            every card, with its set and picture
  starter-pages.py sql underwater > Backend/supabase/migrations/<stamp>_<name>.sql
"""
import json
import pathlib
import sys
import urllib.parse
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

API = "https://api.mybinder.tamago.studio/rest/v1"
PAGES = pathlib.Path(__file__).resolve().parent.parent / "catalog" / "starter-pages"
CAPACITY = {"pocket4": 4, "pocket9": 9, "pocket12": 12, "pocket16": 16}


def fetch(path, **query):
    url = f"{API}/{path}?{urllib.parse.urlencode(query)}"
    for attempt in range(3):
        try:
            with urllib.request.urlopen(url, timeout=30) as reply:
                return json.load(reply)
        except urllib.error.URLError:  # a dropped connection, or an error reply
            if attempt == 2:
                raise


def check(page):
    """The page's catalog cards in pocket order; exits on anything that wouldn't publish."""
    problems, found = [], []
    if len(page["cards"]) != CAPACITY[page["layout"]]:
        problems.append(f"{len(page['cards'])} cards for {page['layout']}")
    for card in page["cards"]:
        rows = fetch("cards", select="id,name,number,rarity,image_base,card_sets(name)",
                     language=f"eq.{card['language']}", tcgdex_id=f"eq.{card['tcgdexId']}")
        label = f"{card['language']} {card['tcgdexId']}"
        if not rows:
            problems.append(f"{label}: not in the catalog")
        elif rows[0]["name"] != card["name"]:
            problems.append(f"{label}: is {rows[0]['name']}, not {card['name']}")
        elif not rows[0]["image_base"]:
            problems.append(f"{label}: has no picture")
        else:
            found.append(rows[0])
    if problems:
        sys.exit(f"{page['title']}:\n  " + "\n  ".join(problems))
    return found


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in ("check", "sql"):
        sys.exit(__doc__)
    pages = [json.loads((PAGES / f"{name}.json").read_text()) for name in sys.argv[2:]]
    with ThreadPoolExecutor(4) as pool:
        checked = list(zip(pages, pool.map(check, pages)))
    if sys.argv[1] == "check":
        for page, cards in checked:
            print(page["title"])
            for card in cards:
                print(f"  {card['name']} · {card['card_sets']['name']} · {card['number']} · {card['image_base']}")
        return
    print("-- Starter pages, written by Backend/scripts/starter-pages.py. To take one down:")
    print("-- update public.pages set visibility = 'private' where id = '<id>';")
    print("-- A database with no catalog yet (tests, a new install) skips them.")
    print("do $do$ begin\n  if not exists (select 1 from public.cards) then return; end if;")
    for page in pages:
        payload = json.dumps(page, ensure_ascii=False, indent=2)
        assert "$page$" not in payload
        print(f"  perform public.publish_starter_page($page${payload}$page$::jsonb);")
    print("end $do$;")


main()
