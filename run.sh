#!/usr/bin/env bash
# =============================================================================
# SUSTAIN — ONE command to set up and run the whole app.
#
#     ./run.sh
#
# Brings up everything on a single port: the FastAPI backend serves BOTH the API
# and the built frontend at  http://localhost:8000  (no separate dev server).
# Idempotent and safe to re-run. Skips the frontend rebuild when nothing changed
# (set FORCE_BUILD=1 to force one).
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(pwd)"

# ---- config (local dev: Postgres trust-auth as the current OS user) ----
export POSTGRES_HOST="${POSTGRES_HOST:-localhost}"
export POSTGRES_PORT="${POSTGRES_PORT:-5432}"
export POSTGRES_DB="${POSTGRES_DB:-homoeo_dev}"
export POSTGRES_USER="${POSTGRES_USER:-$(whoami)}"
export POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-}"
export SECRET_KEY="${SECRET_KEY:-dev-secret-change-me}"
export ANTHROPIC_API_KEY="${ANTHROPIC_API_KEY:-}"      # set to enable real AI
export FRONTEND_DIST="$ROOT/frontend/dist"
export VECTOR_STORE_DIR="$ROOT/knowledge_base/_index"
PORT="${PORT:-8000}"

say() { printf "\n\033[1;36m==> %s\033[0m\n" "$1"; }
die() { printf "\n\033[1;31m!! %s\033[0m\n" "$1"; exit 1; }

# ---- 0. Postgres must be reachable ----
say "Checking Postgres ($POSTGRES_HOST:$POSTGRES_PORT)"
if ! pg_isready -q -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" 2>/dev/null; then
  echo "   not up — trying to start it via Homebrew..."
  brew services start postgresql@16 >/dev/null 2>&1 || brew services start postgresql >/dev/null 2>&1 || true
  sleep 3
fi
pg_isready -q -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" 2>/dev/null \
  || die "Postgres isn't running. Start it (e.g. 'brew services start postgresql@16') and re-run."
createdb "$POSTGRES_DB" 2>/dev/null && echo "   created database '$POSTGRES_DB'" || echo "   database '$POSTGRES_DB' ready"

# ---- 1. iCloud hygiene: drop phantom '* 2' dupes that slow/break the build ----
if [ -d frontend/node_modules ]; then
  dupes=$(find frontend/node_modules -maxdepth 4 -name "* 2" 2>/dev/null | wc -l | tr -d ' ')
  if [ "$dupes" != "0" ]; then
    say "Removing $dupes iCloud duplicate folders from node_modules"
    find frontend/node_modules -maxdepth 4 -name "* 2" -exec rm -rf {} + 2>/dev/null || true
  fi
fi

# ---- 2. Backend venv + deps ----
say "Backend environment"
[ -d backend/.venv ] || python3 -m venv backend/.venv
# shellcheck disable=SC1091
source backend/.venv/bin/activate
python -m ensurepip --upgrade -q 2>/dev/null || true
python -m pip install -q -r backend/requirements-dev.txt

# ---- 3. Migrations + knowledge-base seed ----
say "Applying database migrations"
( cd backend && alembic upgrade head )
say "Seeding materia medica (idempotent)"
PYTHONPATH="$ROOT/backend" python scripts/seed/index_knowledge_base.py || echo "   (seed skipped)"

# ---- 4. Frontend deps + build (skip when up to date) ----
say "Frontend"
[ -d frontend/node_modules ] || ( echo "   installing deps..."; cd frontend && npm ci )
need_build=1
if [ -f frontend/dist/index.html ] && [ "${FORCE_BUILD:-0}" != "1" ]; then
  changed=$(find frontend/src frontend/index.html frontend/vite.config.ts frontend/package.json \
              -type f -newer frontend/dist/index.html 2>/dev/null | head -1)
  [ -z "$changed" ] && need_build=0
fi
if [ "$need_build" = "1" ]; then
  echo "   building (can be slow inside iCloud/Desktop — see note at the end)..."
  ( cd frontend && npm run build )
else
  echo "   already up to date (FORCE_BUILD=1 to rebuild)."
fi

# ---- 5. Serve API + frontend on one port ----
say "SUSTAIN is ready → http://localhost:$PORT"
echo "   Doctor portal:  http://localhost:$PORT/"
echo "   Patient portal: http://localhost:$PORT/portal/login"
echo "   (Ctrl-C to stop)"
exec uvicorn app.main:app --app-dir backend --host 0.0.0.0 --port "$PORT"
