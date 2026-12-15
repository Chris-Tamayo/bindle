#!/usr/bin/env bash
# Copies every set's official picture into the set-images bucket, a few per call
# to the sync-set-images function (Backend/README.md, "Set pictures").
# Usage: SUPABASE_URL=... INGEST_TOKEN=... Backend/scripts/sync-set-images.sh [en|ja]   (both when omitted)
#        ... Backend/scripts/sync-set-images.sh ja dry   # show the matches, copy nothing
set -uo pipefail
: "${SUPABASE_URL:?set SUPABASE_URL}"
: "${INGEST_TOKEN:?set INGEST_TOKEN}"
langs="${1:-en ja}"
call() {
  curl -sS --fail-with-body --max-time 170 -X POST -H "Authorization: Bearer $INGEST_TOKEN" \
    "$SUPABASE_URL/functions/v1/sync-set-images?$1"
}
for lang in $langs; do
  if [ "${2:-}" = "dry" ]; then
    call "lang=$lang&dry=1" | python3 -c 'import json,sys; r=json.load(sys.stdin); print(json.dumps({k: v for k, v in r.items() if k != "matches"}, ensure_ascii=False, indent=1)); [print(" ", m["how"], "|", m["set"], "|", m["image"]) for m in r.get("matches", [])]'
    continue
  fi
  while true; do
    if ! result=$(call "lang=$lang&limit=8"); then
      echo "[$lang] call failed: ${result:0:300}"
      break
    fi
    line=$(echo "$result" | python3 -c 'import json,sys; r=json.load(sys.stdin); print(len(r["copied"]), r["pending"], r["matched"], r["official"]); [print("  !", e["set"], e["error"], file=sys.stderr) for e in r["errors"]]')
    read -r copied pending matched official <<<"$line"
    echo "[$lang] copied $copied, $pending still to do ($matched of $official official pictures matched)"
    if [ "$pending" -eq 0 ] || [ "$copied" -eq 0 ]; then break; fi
  done
done
