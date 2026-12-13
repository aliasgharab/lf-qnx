#!/usr/bin/env bash
# Determinism check: run a program on the QNX VM repeatedly and hash its
# logical output. Lingua Franca guarantees the same logical output for the
# same input regardless of scheduling, so every run must hash the same.
# Run this idle: a deadline safe-stop is a physical-time event by design,
# so a stressed run that misses a deadline may legitimately differ.
#
#   scripts/determinism.sh <binary> [runs] [output-dir]
#
# Output: per-run CSVs plus a summary.txt with one SHA-256 per run.
# Only lines that look like "<logical_ns>,<command>" are hashed, so the
# runtime's start banner and elapsed-time lines never count.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)

[ $# -ge 1 ] || { sed -n '2,12p' "$0"; exit 2; }
bin=$(realpath "$1")
runs=${2:-20}
case "$runs" in
  ''|*[!0-9]*) echo "runs must be a positive integer, got: $runs" >&2; exit 2 ;;
esac
[ "$runs" -ge 1 ] || { echo "runs must be at least 1" >&2; exit 2; }
stamp=$(date +%Y%m%d-%H%M%S)
outdir=${3:-"$REPO/results/determinism/$stamp"}
mkdir -p "$outdir"
summary="$outdir/summary.txt"

echo "binary: $bin" > "$summary"
echo "runs:   $runs" >> "$summary"
fails=0
for i in $(seq 1 "$runs"); do
  log="$outdir/run$i.log"
  csv="$outdir/run$i.csv"
  # deploy.sh uploads under a fresh name each time (QNX keeps a just-run
  # binary busy) and prints the program's stdout plus runtime banners.
  # Record a failed run instead of aborting under set -e with no verdict.
  if ! "$REPO/scripts/deploy.sh" "$bin" > "$log" 2>&1; then
    echo "run $i: FAILED (deploy/run)" >> "$summary"
    fails=1
    continue
  fi
  grep -E '^[0-9]+,-?[0-9]+$' "$log" > "$csv" || true
  lines=$(wc -l < "$csv")
  if [ "$lines" -eq 0 ]; then
    # Empty output must never PASS by hashing all runs to the empty hash.
    echo "run $i: FAILED (no CSV lines in output)" >> "$summary"
    fails=1
    continue
  fi
  hash=$(sha256sum "$csv" | cut -d' ' -f1)
  echo "run $i: $lines lines  sha256=$hash" >> "$summary"
  if grep -q SAFE-STOP "$log"; then
    echo "run $i: WARNING deadline safe-stop fired (rerun idle)" >> "$summary"
  fi
done

distinct=$(grep -oE 'sha256=[a-f0-9]+' "$summary" | sort -u | wc -l || true)
echo "distinct hashes: $distinct" >> "$summary"
if [ "$distinct" -eq 1 ] && [ "$fails" -eq 0 ]; then
  echo "PASS: all $runs runs produced identical logical output" >> "$summary"
else
  echo "FAIL: outputs differ across runs (see summary.txt)" >> "$summary"
  fails=1
fi
cat "$summary"
exit $fails
