#!/usr/bin/python3
"""Check that the card catalog on AWS is complete, by comparing it with Supabase.

Reads both through their public APIs (read only, nothing is changed) and checks:
  - sets:   every set exists on both sides, with the same name, series, release
            date, card totals, logo, symbol and official picture
  - counts: every set holds the same number of cards on both sides
  - cards:  every card exists on both sides, with the same name, number, set,
            rarity, printings, picture and TCGplayer link
  - prices: how many cards have a price on each side (they are taken at
            different times, so the amounts are not compared), and how much
            price history from earlier months a sample of cards has
  - pictures, with --pictures: the files really load on AWS

Usage, from the repository (Python 3.9+, nothing to install, a few minutes):
  Backend/scripts/verify-catalog.py
  Backend/scripts/verify-catalog.py --pictures 500      # also load 500 random card pictures and every set picture
  Backend/scripts/verify-catalog.py --csv ~/Desktop/differences.csv

It connects by itself: both addresses are below, and the Supabase key is the
public one the app used to ship with. OLD_URL, OLD_KEY and NEW_URL replace them.
Exit code: 0 when everything matches, 1 when something differs,
2 when the check could not run.
"""
import argparse
import collections
import concurrent.futures
import csv
import datetime
import json
import os
import pathlib
import random
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

OLD_URL = "https://hzaoaxicbgthpyuxmmsh.supabase.co"
OLD_KEY = "sb_publishable_P1JbgBFbm65QnLDOVrcZyA_ElODXzWt"  # public, read only
NEW_URL = "https://api.mybinder.tamago.studio"
PAGE = 1000  # both APIs return at most 1,000 rows a request
WORKERS = 6
HISTORY_SAMPLE = 300
USER_AGENT = "MyBinderCatalogCheck/1.0"

SET_FIELDS = {
    "name": "name", "series_name": "series", "release_date": "release date",
    "total_cards": "total cards", "official_cards": "official cards",
    "logo_url": "logo", "symbol_url": "symbol", "official_image_url": "official picture",
}
CARD_FIELDS = {
    "name": "name", "number": "number", "set": "set", "rarity": "rarity",
    "variants": "printings", "image_base": "picture", "tcgplayer": "TCGplayer link",
}


class CannotRun(Exception):
    pass


def fetch(request, timeout=60, tries=5):
    """The response body. Retries network trouble and server errors."""
    for attempt in range(tries):
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if error.code < 500 and error.code != 429:
                raise
            if attempt == tries - 1:
                raise
        except OSError:
            if attempt == tries - 1:
                raise
        time.sleep(2 * (attempt + 1))


class Api:
    def __init__(self, name, url, key):
        self.name, self.url, self.key = name, url.rstrip("/"), key

    def get(self, table, params):
        query = urllib.parse.urlencode(params)
        request = urllib.request.Request(f"{self.url}/rest/v1/{table}?{query}",
                                         headers={"apikey": self.key, "user-agent": USER_AGENT})
        try:
            return json.loads(fetch(request))
        except (OSError, ValueError) as error:
            raise CannotRun(f"{self.name} did not answer for {table}: {error}") from error

    def part(self, table, columns, key, low, high):
        """Every row whose uuid `key` is in [low, high), in steps of PAGE."""
        rows, bound = [], f"gte.{low}"
        while True:
            params = [("select", columns), ("order", key), ("limit", PAGE), (key, bound)]
            if high:
                params.append((key, f"lt.{high}"))
            page = self.get(table, params)
            rows += page
            if len(page) < PAGE:
                return rows
            bound = f"gt.{page[-1][key]}"

    def rows(self, table, columns, pool):
        """The whole table, read in 16 slices by the first digit of its id."""
        starts = [f"{digit}0000000-0000-0000-0000-000000000000" for digit in "0123456789abcdef"]
        jobs = [pool.submit(self.part, table, columns, "id", low, high)
                for low, high in zip(starts, starts[1:] + [None])]
        return [row for job in jobs for row in job.result()]

    def priced_cards(self, pool):
        """Ids of the cards that have a price. A card can have one per printing,
        so pages are read by offset, in a fixed order."""
        def page(offset):
            return self.get("latest_prices", [("select", "card_id"), ("order", "card_id,source,variant"),
                                              ("limit", PAGE), ("offset", offset)])
        found, offset = set(), 0
        while True:
            pages = list(pool.map(page, range(offset, offset + PAGE * WORKERS, PAGE)))
            for rows in pages:
                found.update(row["card_id"] for row in rows)
            if any(len(rows) < PAGE for rows in pages):
                return found
            offset += PAGE * WORKERS


def history_points(api, cards, keys):
    """How many price history rows from before this month these cards have."""
    ids = [cards[key]["id"] for key in keys]
    month = datetime.date.today().replace(day=1).isoformat()

    def count(some):  # ten cards at a time stay under the 1,000 rows of one request
        return len(api.get("price_history", [("select", "card_id"), ("card_id", f"in.({','.join(some)})"),
                                             ("day", f"lt.{month}"), ("limit", PAGE)]))
    with concurrent.futures.ThreadPoolExecutor(WORKERS) as pool:
        return sum(pool.map(count, [ids[i:i + 10] for i in range(0, len(ids), 10)]))


def without_host(url):
    """Set pictures were copied, so only the host differs."""
    marker = "/storage/v1/object/public/"
    return url[url.index(marker):] if url and marker in url else url


def load(api):
    with concurrent.futures.ThreadPoolExecutor(WORKERS) as pool:
        sets = api.rows("card_sets", "id,language,tcgdex_id," + ",".join(SET_FIELDS), pool)
        cards = api.rows("cards", "id,language,tcgdex_id,set_id,name,number,rarity,variants,image_base,"
                                  "duplicate_of,tcgplayer:provider_ids->>tcgplayer", pool)
        priced = api.priced_cards(pool)
    set_keys = {s["id"]: (s["language"], s["tcgdex_id"]) for s in sets}
    for s in sets:
        s["official_image_path"] = s["official_image_url"]
        s["official_image_url"] = without_host(s["official_image_url"])
    for c in cards:
        c["set"] = set_keys.get(c["set_id"], ("?", "?"))[1]
        c["variants"] = sorted(c["variants"] or [])
        c["priced"] = c["id"] in priced
    print(f"  read {api.name}: {len(sets):,} sets, {len(cards):,} cards, {len(priced):,} cards with a price")
    if not sets or not cards:
        raise CannotRun(f"{api.name} returned no sets or no cards.")
    return ({(s["language"], s["tcgdex_id"]): s for s in sets},
            {(c["language"], c["tcgdex_id"]): c for c in cards})


class Report:
    def __init__(self, show):
        self.show, self.failed, self.rows = show, 0, []

    def check(self, title, problems):
        """problems: (language, id, name, what is on Supabase, what is on AWS)."""
        print(f"  {'ok  ' if not problems else 'DIFF'}  {title}" + (f": {len(problems):,}" if problems else ""))
        for language, key, name, old, new in problems[:self.show]:
            print(f"          {language} {key} {name}: Supabase {old!r}, AWS {new!r}")
        if len(problems) > self.show:
            print(f"          and {len(problems) - self.show:,} more (--csv FILE lists them all)")
        self.failed += bool(problems)
        self.rows += [(title, *problem) for problem in problems]


def compare(report, kind, old, new, fields):
    def label(rows, keys, before, after):
        return [(*key, rows[key]["name"], before, after) for key in sorted(keys)]

    report.check(f"every Supabase {kind} is on AWS", label(old, old.keys() - new.keys(), "present", "missing"))
    report.check(f"AWS has no extra {kind}s", label(new, new.keys() - old.keys(), "missing", "present"))
    both = sorted(old.keys() & new.keys())
    for field, title in fields.items():
        report.check(f"{kind} {title}", [(*key, old[key]["name"], old[key][field], new[key][field])
                                         for key in both if old[key][field] != new[key][field]])


def picture_address(image_base):
    """The small picture the app shows in grids (CardRef.imageURL)."""
    if image_base.startswith("https://tcgplayer-cdn.tcgplayer.com/product/"):
        return image_base + "_400w.jpg"
    if image_base.startswith("https://img.cardcorpus.com/s1/"):
        return image_base.replace("/s1/", "/s1/480/") + ".avif"
    return image_base + "/low.webp"


def picture_loads(url):
    try:
        fetch(urllib.request.Request(url, method="HEAD", headers={"user-agent": USER_AGENT}), timeout=20, tries=2)
        return True
    except (OSError, ValueError):
        return False


def check_pictures(report, sets, cards, sample):
    jobs = [(key, s["name"], url) for key, s in sets.items()
            for url in (s["official_image_path"],) if url]
    with_picture = [(key, c["name"], picture_address(c["image_base"])) for key, c in cards.items() if c["image_base"]]
    jobs += random.sample(with_picture, min(sample, len(with_picture)))
    with concurrent.futures.ThreadPoolExecutor(WORKERS) as pool:
        loaded = list(pool.map(lambda job: picture_loads(job[2]), jobs))
    report.check(f"{len(jobs):,} pictures load", [(*key, name, "loads", url)
                                                  for (key, name, url), ok in zip(jobs, loaded) if not ok])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--pictures", type=int, default=0, metavar="N", help="also load N random card pictures and every official set picture")
    parser.add_argument("--csv", type=pathlib.Path, help="write every difference to this file")
    parser.add_argument("--show", type=int, default=5, help="differences to print for each check (default 5)")
    args = parser.parse_args()

    print("Reading both databases...")
    old_api = Api("Supabase", os.environ.get("OLD_URL", OLD_URL), os.environ.get("OLD_KEY", OLD_KEY))
    new_api = Api("AWS", os.environ.get("NEW_URL", NEW_URL), os.environ.get("NEW_KEY", "mybinder"))
    old_sets, old_cards = load(old_api)
    new_sets, new_cards = load(new_api)
    report = Report(args.show)

    print("\nSets")
    compare(report, "set", old_sets, new_sets, SET_FIELDS)
    old_counts = collections.Counter((c["language"], c["set"]) for c in old_cards.values())
    new_counts = collections.Counter((c["language"], c["set"]) for c in new_cards.values())
    report.check("cards in each set", [(*key, (old_sets.get(key) or new_sets.get(key) or {"name": "?"})["name"],
                                        old_counts[key], new_counts[key])
                                       for key in sorted(old_counts.keys() | new_counts.keys())
                                       if old_counts[key] != new_counts[key]])

    print("\nCards")
    compare(report, "card", old_cards, new_cards, CARD_FIELDS)

    if args.pictures:
        print("\nPictures on AWS")
        check_pictures(report, new_sets, new_cards, args.pictures)

    print("\nTotals                      Supabase         AWS")
    def total(title, count):
        print(f"  {title:<22}{count(old_sets, old_cards):>12,}{count(new_sets, new_cards):>12,}")
    for language in ("en", "ja"):
        total(f"{language} sets", lambda s, c: sum(k[0] == language for k in s))
        total(f"{language} cards", lambda s, c: sum(k[0] == language for k in c))
        total(f"{language} without picture", lambda s, c: sum(k[0] == language and not v["image_base"] for k, v in c.items()))
        total(f"{language} with a price", lambda s, c: sum(k[0] == language and v["priced"] for k, v in c.items()))

    priced = sorted(key for key in old_cards.keys() & new_cards.keys()
                    if old_cards[key]["priced"] and new_cards[key]["priced"])
    sample = random.sample(priced, min(HISTORY_SAMPLE, len(priced)))
    print(f"\nPrice history from earlier months, for {len(sample)} random cards: "
          f"{history_points(old_api, old_cards, sample):,} prices on Supabase, "
          f"{history_points(new_api, new_cards, sample):,} on AWS")

    # Not a difference between the two: sets that hold fewer cards than the set says it has.
    short = [(key, s["name"], new_counts[key], s["total_cards"]) for key, s in sorted(new_sets.items())
             if s["total_cards"] and new_counts[key] < s["total_cards"]]
    if short:
        print(f"\nFor information: {len(short)} sets on AWS hold fewer cards than their stated total")
        for (language, key), name, have, total_cards in short[:20]:
            print(f"  {language} {key} {name}: {have} of {total_cards}")
        if len(short) > 20:
            print(f"  and {len(short) - 20} more")

    if args.csv:
        with open(args.csv.expanduser(), "w", newline="", encoding="utf-8") as out:
            writer = csv.writer(out)
            writer.writerow(["check", "language", "id", "name", "supabase", "aws"])
            writer.writerows(report.rows)
        print(f"\nWrote {len(report.rows):,} differences to {args.csv}")

    print(f"\n{'Everything matches.' if not report.failed else f'{report.failed} checks found differences.'}")
    return 1 if report.failed else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except CannotRun as error:
        print(f"Could not run: {error}", file=sys.stderr)
        sys.exit(2)
