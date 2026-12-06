#!/usr/bin/env bash
# Read image.txt (or IMAGE_LINE), keep only this shard's lines, copy in parallel.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LIST="${ROOT}/image.txt"
ONE="${ROOT}/scripts/sync-one.sh"
SHARD_ID="${SHARD_ID:-0}"
SHARD_COUNT="${SHARD_COUNT:-1}"
PARALLEL="${PARALLEL:-3}"
IMAGE_LINE="${IMAGE_LINE:-}"

chmod +x "$ONE" || true

if [ -n "$(echo "$IMAGE_LINE" | xargs)" ]; then
  mapfile -t LINES < <(printf '%s\n' "$(echo "$IMAGE_LINE" | xargs)")
  SHARD_ID=0
  SHARD_COUNT=1
else
  [ -f "$LIST" ] || { echo "missing ${LIST}"; exit 1; }
  mapfile -t LINES < <(
    awk -v id="$SHARD_ID" -v n="$SHARD_COUNT" '
      {
        raw=$0
        sub(/#.*/, "", raw)
        gsub(/^[ \t]+|[ \t]+$/, "", raw)
        if (raw == "") next
        if (i % n == id) print raw
        i++
      }
    ' "$LIST"
  )
fi

echo "shard ${SHARD_ID}/${SHARD_COUNT} images=${#LINES[@]} parallel=${PARALLEL}"
[ "${#LINES[@]}" -gt 0 ] || { echo "nothing in this shard"; exit 0; }

printf '%s\n' "${LINES[@]}" | xargs -r -P "$PARALLEL" -I{} bash "$ONE" {}
exit $?
