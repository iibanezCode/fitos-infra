#!/bin/sh
set -eu

usage() {
  printf '%s\n' "Usage: scripts/seed-demo.sh [--reset]" >&2
  exit 2
}

reset=""
case $# in
  0) ;;
  1) [ "$1" = "--reset" ] || usage; reset="--reset" ;;
  *) usage ;;
esac

cd "$(dirname "$0")/.."

# The permission variable is set only for this exec, never in the stack.
if [ -n "$reset" ]; then
  docker compose exec -T -e FITOS_ALLOW_DEMO_SEED=true backend python -m app.seed_demo --reset
else
  docker compose exec -T -e FITOS_ALLOW_DEMO_SEED=true backend python -m app.seed_demo
fi

printf '%s\n' "FitOS demo seed finished. Sign in as demo@demo.fitos.local (password in README.md)."
