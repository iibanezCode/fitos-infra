#!/bin/sh
set -eu

base_url=${1:-http://127.0.0.1:8080}

health=$(curl --fail --silent --show-error --max-time 10 "$base_url/api/health")
printf '%s\n' "$health" | grep -q '"service":"fitos-backend"'
printf '%s\n' "$health" | grep -q '"status":"ok"'

page=$(curl --fail --silent --show-error --max-time 10 "$base_url/")
printf '%s\n' "$page" | grep -q 'API conectada'

printf '%s\n' "FitOS smoke check passed."
