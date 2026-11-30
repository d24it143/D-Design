#!/usr/bin/env bash
# The whole app on one machine: the API, the worker and the web, together.
#   ./scripts/dev.sh            then open http://localhost:3000
# Needs ./scripts/setup.sh once, the repo-root .env (.env.example lists it)
# and web/.env.local with AUTH_DATABASE_URL and BETTER_AUTH_SECRET.
# Ctrl+C stops all three.
set -euo pipefail
cd "$(dirname "$0")/.."

export PATH="$HOME/.local/bin:$HOME/.nvm/versions/node/v22.22.2/bin:$PATH"

if [ -f .env ]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

export BETTER_AUTH_URL="${BETTER_AUTH_URL:-http://localhost:3000}"

if [ -z "${AUTH_DATABASE_URL:-}" ]; then
  export AUTH_DISABLED="${AUTH_DISABLED:-1}"
fi

pids=()
trap '[ ${#pids[@]} -gt 0 ] && kill "${pids[@]}" 2>/dev/null || true; wait' EXIT INT TERM

# Ensure local postgres is running if cluster exists
if [ -d "$HOME/.local/share/d-design-postgres" ] && [ -x /Library/PostgreSQL/18/bin/pg_isready ]; then
  if ! /Library/PostgreSQL/18/bin/pg_isready -p 5433 >/dev/null 2>&1; then
    echo "Starting local PostgreSQL on port 5433..."
    /Library/PostgreSQL/18/bin/pg_ctl -D "$HOME/.local/share/d-design-postgres" -o "-p 5433" -l "$HOME/.local/share/d-design-postgres/logfile" start
    sleep 1
  fi
fi

if [ -n "${APP_DATABASE_URL:-}" ]; then
  (cd api && uv run alembic upgrade head)
else
  echo "APP_DATABASE_URL not set; using local file store (data/)"
fi

(cd api && exec uv run uvicorn app:serve --factory --host 0.0.0.0 --port 8000) & pids+=($!)
(cd api && exec uv run python worker.py) & pids+=($!)
(cd web && exec pnpm dev --hostname 0.0.0.0 --port 3000) & pids+=($!)
wait
