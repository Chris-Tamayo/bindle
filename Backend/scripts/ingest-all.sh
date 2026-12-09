#!/usr/bin/env bash
# Full TCGdex backfill, one batch of sets per call to the ingest-tcgdex function.
# Usage: SUPABASE_URL=... INGEST_TOKEN=... Backend/scripts/ingest-all.sh [en ja]
set -euo pipefail
: "${SUPABASE_URL:?set SUPABASE_URL}"
: "${INGEST_TOKEN:?set INGEST_TOKEN}"
LANGS=("$@")
[ ${#LANGS[@]} -eq 0 ] && LANGS=(en ja)

for lang in "${LANGS[@]}"; do
  offset=0
  while [ -n "$offset" ]; do
    echo "[$lang] sets from $offset"
    result=$(curl -sS --fail-with-body -X POST \
      -H "Authorization: Bearer $INGEST_TOKEN" \
      "$SUPABASE_URL/functions/v1/ingest-tcgdex?lang=$lang&offset=$offset&limit=15")
    echo "$result" | python3 -c 'import json,sys; r=json.load(sys.stdin); ps=r["processed"]; errs=[p for p in ps if p.get("error")]; n=len(ps); c=sum(p.get("cards", 0) for p in ps); print(f"  {n} sets, {c} cards, {len(errs)} errors"); [print("  !", p["set"], p["error"]) for p in errs]'
    offset=$(echo "$result" | python3 -c 'import json,sys; n=json.load(sys.stdin)["nextOffset"]; print("" if n is None else n)')
  done
done
