#!/usr/bin/env bash
# Full TCGplayer (tcgcsv) pass, a few groups per call to the ingest-tcgplayer function.
# Usage: SUPABASE_URL=... INGEST_TOKEN=... Backend/scripts/ingest-tcgplayer.sh ja|images|extras
#        ... Backend/scripts/ingest-tcgplayer.sh images 24837,1938    # just these TCGplayer groups
# A call that fails is reported and skipped, so one bad batch never stops the pass;
# the groups it covered come round again in the nightly rotation (or re-run them by id).
set -uo pipefail
: "${SUPABASE_URL:?set SUPABASE_URL}"
: "${INGEST_TOKEN:?set INGEST_TOKEN}"
case "${1:-}" in
  ja) query="lang=ja" ;;
  images) query="lang=en&images=1" ;;
  extras) query="lang=en&extras=1" ;;
  *) echo "usage: $0 ja|images|extras [group ids]" >&2; exit 2 ;;
esac
if [ -n "${2:-}" ]; then query="$query&groups=$2"; fi

failed=0
offset=0
while [ -n "$offset" ]; do
  echo "[$1] groups from $offset"
  if ! result=$(curl -sS --fail-with-body --max-time 170 -X POST \
      -H "Authorization: Bearer $INGEST_TOKEN" \
      "$SUPABASE_URL/functions/v1/ingest-tcgplayer?$query&offset=$offset&limit=10"); then
    echo "  ! call failed: ${result:0:300}"
    failed=$((failed + 1))
    if [ -n "${2:-}" ]; then break; fi
    offset=$((offset + 10))
    continue
  fi
  echo "$result" | python3 -c 'import json,sys; r=json.load(sys.stdin); ps=r["processed"]; errs=[p for p in ps if p.get("error")]; c=sum(p.get("cards", 0) for p in ps); print(f"  {len(ps)} groups, {c} cards, {len(errs)} errors"); [print("  !", p["group"], p["name"], p["error"]) for p in errs]'
  offset=$(echo "$result" | python3 -c 'import json,sys; n=json.load(sys.stdin)["nextOffset"]; print("" if n is None else n)')
  total=$(echo "$result" | python3 -c 'import json,sys; print(json.load(sys.stdin)["totalGroups"])')
  if [ -n "$offset" ] && [ "$offset" -ge "$total" ]; then offset=""; fi
done
echo "[$1] done, $failed failed calls"
