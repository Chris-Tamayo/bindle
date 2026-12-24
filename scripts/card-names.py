#!/usr/bin/env python3
"""Rebuilds Resources/Names/card-names.txt: every name printed on a card in the
catalog, English (from the live catalog) and Japanese (from
Backend/catalog/japanese-names.csv), one per line. The scanner uses it to correct
names it read nearly right. Read only. Run it after big catalog imports:
  scripts/card-names.py <catalog API URL> <anon key>
"""
import concurrent.futures
import csv
import json
import pathlib
import re
import sys
import urllib.request

api, key = sys.argv[1].rstrip("/"), sys.argv[2]


def call(function, **arguments):
    request = urllib.request.Request(
        f"{api}/rest/v1/rpc/{function}",
        data=json.dumps(arguments).encode(),
        headers={"apikey": key, "Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


root = pathlib.Path(__file__).parent.parent
with open(root / "Backend/catalog/japanese-names.csv", encoding="utf-8") as file:
    names = {row["name_ja"].strip() for row in csv.DictReader(file)}
sets = [card_set["id"] for card_set in call("list_card_sets", lang="en")]
with concurrent.futures.ThreadPoolExecutor(6) as pool:
    for cards in pool.map(lambda card_set: call("set_cards", target_set=card_set), sets):
        names |= {re.sub(r"\s*[(\[].*$", "", card["name"]).strip() for card in cards}
names = sorted(name for name in names if len(name) > 1 and "___" not in name)
path = root / "Resources/Names/card-names.txt"
path.parent.mkdir(exist_ok=True)
path.write_text("\n".join(names) + "\n", encoding="utf-8")
print(f"{len(names)} names")
