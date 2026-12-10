#!/usr/bin/env bash
# Full TCGplayer (tcgcsv) pass, a few groups per call to the ingest-tcgplayer function.
# Usage: SUPABASE_URL=... INGEST_TOKEN=... Backend/scripts/ingest-tcgplayer.sh ja|images|extras
set -euo pipefail
: "${SUPABASE_URL:?set SUPABASE_URL}"
: "${INGEST_TOKEN:?set INGEST_TOKEN}"
case "${1:-}" in
  ja) query="lang=ja" ;;
  images) query="lang=en&images=1" ;;
  extras) query="lang=en&extras=1" ;;
  *) echo "usage: $0 ja|images|extras" >&2; exit 2 ;;
esac

offset=0
while [ -n "$offset" ]; do
  echo "[$1] groups from $offset"
  result=$(curl -sS --fail-with-body -X POST \
    -H "Authorization: Bearer $INGEST_TOKEN" \
    "$SUPABASE_URL/functions/v1/ingest-tcgplayer?$query&offset=$offset&limit=10")
  echo "$result" | python3 -c 'import json,sys; r=json.load(sys.stdin); ps=r["processed"]; errs=[p for p in ps if p.get("error")]; c=sum(p.get("cards", 0) for p in ps); print(f"  {len(ps)} groups, {c} cards, {len(errs)} errors"); [print("  !", p["name"], p["error"]) for p in errs]'
  offset=$(echo "$result" | python3 -c 'import json,sys; n=json.load(sys.stdin)["nextOffset"]; print("" if n is None else n)')
done
