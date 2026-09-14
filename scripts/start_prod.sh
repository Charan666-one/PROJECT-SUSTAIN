#!/usr/bin/env sh
# Production start: apply migrations, seed the knowledge base, then serve.
set -e

cd /app/backend

echo "==> Applying database migrations"
alembic upgrade head

echo "==> Seeding materia medica knowledge base (idempotent)"
PYTHONPATH=/app/backend python /app/scripts/seed/index_knowledge_base.py || echo "   (seed skipped)"

echo "==> Starting gunicorn on :${PORT:-8000}"
exec gunicorn app.main:app \
  -k uvicorn.workers.UvicornWorker \
  -w "${WEB_CONCURRENCY:-2}" \
  -b "0.0.0.0:${PORT:-8000}" \
  --access-logfile - --error-logfile -
