#!/usr/bin/python3
"""Check every set's series and release date in the live database against
Backend/catalog/verified-sets.csv (read only, nothing is changed).

Usage, from the repository (Python 3.9+, nothing to install, a few seconds):
  Backend/scripts/verify-sets.py            # what differs, and which sets have no exact date
  Backend/scripts/verify-sets.py --quiet    # only what differs

API_URL and API_KEY replace the address below.
Exit code: 0 when everything matches, 1 when something differs, 2 when the check could not run.
"""
import argparse
import collections
import csv
import json
import os
import pathlib
import sys
import urllib.request

URL = os.environ.get("API_URL", "https://api.mybinder.tamago.studio")
KEY = os.environ.get("API_KEY", "mybinder")  # public, read only
FILE = pathlib.Path(__file__).resolve().parents[1] / "catalog/verified-sets.csv"
PAGE = 1000
LENGTH = {"day": 10, "month": 7, "year": 4}


def live_sets():
    rows = []
    while True:
        request = urllib.request.Request(
            f"{URL}/rest/v1/card_sets?select=tcgdex_id,language,name,series_name,release_date,release_date_precision"
            f"&order=id&limit={PAGE}&offset={len(rows)}",
            headers={"apikey": KEY, "user-agent": "MyBinderCatalogCheck/1.0"})
        with urllib.request.urlopen(request, timeout=60) as response:
            page = json.loads(response.read())
        rows += page
        if len(page) < PAGE:
            return {row["tcgdex_id"]: row for row in rows}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--quiet", action="store_true", help="don't list the sets without an exact date")
    args = parser.parse_args()
    with open(FILE, newline="", encoding="utf-8") as lines:
        listed = {row["set_id"]: row for row in csv.DictReader(lines)}
    try:
        live = live_sets()
    except (OSError, ValueError) as error:
        print(f"Could not run: {error}", file=sys.stderr)
        return 2

    problems = []
    for key in sorted(listed.keys() | live.keys()):
        row, here = listed.get(key), live.get(key)
        if not row or not here:
            problems.append(f"{key} {(row or {}).get('set_name') or here['name']}: "
                            + ("not in the database" if row else "new, not in the file yet"))
            continue
        precision = here["release_date_precision"]
        date = (here["release_date"] or "")[:LENGTH.get(precision, 10)]
        if (date, precision or "none") != (row["release_date"], row["date_precision"]):
            problems.append(f"{key} {row['set_name']}: date {date or 'empty'} ({precision or 'not checked'}), "
                            f"file {row['release_date'] or 'empty'} ({row['date_precision']}) {row['date_source']}")
        if row["series"] and here["series_name"] != row["series"]:
            problems.append(f"{key} {row['set_name']}: series {here['series_name']!r}, file {row['series']!r}")

    if not args.quiet:
        print("No exact release date found:")
        for key, row in listed.items():
            if row["date_precision"] != "day":
                print(f"  {key} {row['set_name']}: {row['release_date'] or 'nothing known'}")
    count = collections.Counter(row["date_precision"] for row in listed.values())
    print(f"\n{len(live)} sets in the database, {len(listed)} in the file: {count['day']} with an exact date, "
          f"{count['month']} with a month, {count['year']} with a year, {count['none']} with none.")
    print(f"{len(problems)} differences:" if problems else "The database matches the file.")
    for problem in problems:
        print(f"  {problem}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
