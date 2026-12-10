#!/usr/bin/env python3
"""Backfill TCGplayer price history from the tcgcsv.com daily archive.

tcgcsv keeps one archive per day since 2024-02-08:
  https://tcgcsv.com/archive/tcgplayer/prices-YYYY-MM-DD.ppmd.7z
Each holds {date}/{category}/{group}/prices (same JSON as /tcgplayer/.../prices).
We read categories 3 (Pokemon) and 85 (Pokemon Japan) and send the rows to
public.import_price_history, which maps TCGplayer product ids to our cards
(provider_ids.tcgplayer) and writes price_snapshots for that day. Re-running a
date is harmless.

Usage (needs `7z`/`7zz` on PATH, e.g. `brew install sevenzip`, or `pip install py7zr`):
  SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_KEY=... \\
    Backend/scripts/backfill-price-history.py --every 7 [--start 2024-02-08] [--end 2026-12-09]
"""
import argparse
import datetime as dt
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request

ARCHIVE = "https://tcgcsv.com/archive/tcgplayer/prices-{date}.ppmd.7z"
CATEGORIES = ("3", "85")
USER_AGENT = "BindleCatalog/1.0 (Pokemon binder app; price history backfill)"
CHUNK = 15000


def money(value):
    return round(value, 2) if isinstance(value, (int, float)) and value > 0 else None


def extract(archive: pathlib.Path, into: pathlib.Path) -> None:
    for tool in ("7zz", "7z"):
        if shutil.which(tool):
            subprocess.run([tool, "x", "-y", f"-o{into}", str(archive)], check=True, stdout=subprocess.DEVNULL)
            return
    import py7zr  # type: ignore

    with py7zr.SevenZipFile(archive) as z:
        z.extractall(path=into)


def rows_for(day_dir: pathlib.Path):
    for category in CATEGORIES:
        for prices in (day_dir / category).glob("*/prices"):
            try:
                results = json.loads(prices.read_text()).get("results") or []
            except (ValueError, OSError):
                continue
            for r in results:
                market = money(r.get("marketPrice")) or money(r.get("midPrice"))
                if not isinstance(r.get("productId"), int) or market is None:
                    continue
                yield [r["productId"], r.get("subTypeName") or "Normal", market,
                       money(r.get("lowPrice")), money(r.get("midPrice")), money(r.get("highPrice"))]


def rpc(url: str, key: str, payload: dict) -> int:
    headers = {"apikey": key, "content-type": "application/json"}
    if key.startswith("eyJ"):
        headers["authorization"] = f"Bearer {key}"
    body = json.dumps({"payload": payload}).encode()
    request = urllib.request.Request(f"{url}/rest/v1/rpc/import_price_history", data=body, headers=headers, method="POST")
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=300) as response:
                return int(json.loads(response.read()))
        except Exception as error:  # noqa: BLE001 - retry network/statement timeouts
            if attempt == 3:
                raise
            print(f"    retry after {error}", file=sys.stderr)
            time.sleep(5 * (attempt + 1))
    return 0


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--start", default="2024-02-08")
    parser.add_argument("--end", default=(dt.date.today() - dt.timedelta(days=1)).isoformat())
    parser.add_argument("--every", type=int, default=7, help="days between samples (7 = weekly)")
    args = parser.parse_args()
    url = os.environ["SUPABASE_URL"].rstrip("/")
    key = os.environ["SUPABASE_SERVICE_KEY"]

    # Walk back from the end date so the most recent history lands first.
    day = dt.date.fromisoformat(args.end)
    start = dt.date.fromisoformat(args.start)
    total = 0
    while day >= start:
        date = day.isoformat()
        with tempfile.TemporaryDirectory() as tmp:
            archive = pathlib.Path(tmp) / f"{date}.7z"
            try:
                req = urllib.request.Request(ARCHIVE.format(date=date), headers={"user-agent": USER_AGENT})
                with urllib.request.urlopen(req, timeout=300) as response, open(archive, "wb") as out:
                    shutil.copyfileobj(response, out)
                extract(archive, pathlib.Path(tmp))
            except Exception as error:  # noqa: BLE001 - a missing day is skipped
                print(f"{date}: skipped ({error})")
                day -= dt.timedelta(days=args.every)
                continue
            rows = list(rows_for(pathlib.Path(tmp) / date))
            written = sum(rpc(url, key, {"date": date, "rows": rows[i:i + CHUNK]}) for i in range(0, len(rows), CHUNK))
            total += written
            print(f"{date}: {len(rows)} prices, {written} snapshots written")
        day -= dt.timedelta(days=args.every)
        time.sleep(1)
    print(f"done: {total} snapshots")


if __name__ == "__main__":
    main()
