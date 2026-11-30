#!/bin/sh
# deploy/vtc-refresh.sh - refresh the /vtc/ stats JSON on the web server.
#
# Runs on the server (cron). Downloads the public Trucky hub endpoints for
# CloudFabrik Logistics into OUT as static JSON files that nginx serves at
# /vtc-data/. Only this server ever talks to Trucky; site visitors only ever
# read these pre-generated files. Requires GNU date and curl (any Linux);
# runs under any POSIX sh, including dash, which the server uses as /bin/sh.
#
# By default the JSON lands in vtc-data/ next to this script, which on the
# server is <deploy path>/vtc-data since publish.sh uploads the script there.
# Override with OUT for anything else.
#
# deploy/publish.sh uploads this script to <deploy path>/vtc-refresh.sh and
# runs it once per deploy. The daily cron is installed once by hand, here at
# 04:37 UTC:
#   37 4 * * * sh <deploy path>/vtc-refresh.sh >/dev/null 2>&1
#
# For local development point OUT at static/vtc-data (gitignored, never committed).

set -eu

OUT="${OUT:-$(cd "$(dirname "$0")" && pwd)/vtc-data}"
UA="CloudFabrik Logistics (timv.online)"
BASE="https://e.truckyapp.com/api/v1"
ID=23848
FOUNDING_YEAR=2024

mkdir -p "$OUT"

# GNU date uses -d, BSD date (macOS) uses -v. Support both so the script
# runs on the Linux server and on a Mac.
if date -u -d now >/dev/null 2>&1; then
    months_ago() { date -u -d "-$1 month" +"%Y-%m"; }
else
    months_ago() { date -u -v-"$1"m +"%Y-%m"; }
fi

fetch() {
    # fetch <path> <file>: download to a temp file, then move into place so
    # readers never see a half-written JSON file. A failing endpoint aborts
    # the run and leaves the previous files (and stamp) in place.
    curl -fsS --max-time 20 -A "$UA" -H "Accept: application/json" -o "$OUT/.tmp" "$BASE$1"
    mv "$OUT/.tmp" "$OUT/$2"
}

fetch "/company/$ID" "company.json"
fetch "/company/$ID/stats/aggregated" "alltime.json"
fetch "/company/$ID/jobs?page=1" "jobs.json"

i=0
while [ $i -lt 6 ]; do
    ym=$(months_ago "$i")
    y=${ym%%-*}
    # POSIX sh has no 10#N base notation (dash rejects it), so strip a
    # leading zero with parameter expansion instead.
    m=${ym#*-}
    m=${m#0}
    fetch "/company/$ID/stats/monthly?month=$m&year=$y" "monthly-$y-$m.json"
    i=$((i + 1))
done

y=$(date -u +%Y)
while [ $y -ge $FOUNDING_YEAR ]; do
    fetch "/company/$ID/stats/yearly?year=$y" "yearly-$y.json"
    y=$((y - 1))
done

printf '{"fetched_at": "%s"}\n' "$(LC_ALL=C date -u '+%Y-%m-%dT%H:%M:%SZ')" > "$OUT/.tmp"
mv "$OUT/.tmp" "$OUT/stamp.json"

echo "vtc-refresh: updated $OUT"
