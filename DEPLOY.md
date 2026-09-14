# Deploying SUSTAIN

SUSTAIN ships as **one production container**: the frontend is built and served by
the FastAPI backend from the same origin (no CORS), with a managed Postgres. The
app runs migrations and seeds the knowledge base on start.

> **Before you deploy anything:** this handles patient data. Always deploy behind
> **HTTPS** (managed platforms give you TLS automatically), set a strong
> `SECRET_KEY` (the app refuses to boot in production with the default), and use a
> **managed Postgres with backups**.

---

## Option A — Render (recommended, easiest)

1. Push this repo to GitHub (already done).
2. Render → **New → Blueprint** → pick this repo. It reads [`render.yaml`](render.yaml)
   and creates a **web service** (from the root `Dockerfile`) + a **managed Postgres**.
3. In the service's **Environment**, set:
   - `ANTHROPIC_API_KEY` — your Anthropic key (optional; without it the AI returns
     the retrieved evidence instead of a generated answer).
   - `ALLOWED_ORIGINS` — your service URL, e.g. `https://sustain.onrender.com`.
   - `SECRET_KEY` is generated for you; `POSTGRES_*` are wired from the database.
4. Deploy. Render builds the image, runs `alembic upgrade head`, seeds the KB, and
   serves on `/`. Health check: `/health`.
5. Open the URL → landing page → **Doctor sign in** to create the first clinic.

**Backups:** enable automated backups on the Postgres instance in the dashboard.

---

## Option B — Fly.io (best for **India / DPDP data residency**)

Render/Railway have **no India region** (closest is Singapore). If you need data
to stay in India, use **Fly.io** with the **Mumbai (`bom`)** region:

```bash
fly launch --dockerfile Dockerfile --region bom --no-deploy   # generates fly.toml
fly postgres create --region bom                              # managed Postgres in Mumbai
fly postgres attach <db-name>                                 # sets DATABASE_URL / creds
fly secrets set APP_ENV=production SECRET_KEY=$(openssl rand -hex 32) \
                ANTHROPIC_API_KEY=sk-ant-... ALLOWED_ORIGINS=https://<app>.fly.dev
fly deploy
```
Map the `POSTGRES_*` env vars from the attached database (or adapt `core/config.py`
to read Fly's `DATABASE_URL`). Set `internal_port = 8000` and a `/health` check in
`fly.toml`.

---

## Option C — Railway

New Project → Deploy from repo (uses the root `Dockerfile`) → add a **Postgres**
plugin. Set the same env vars as Render (`APP_ENV=production`, a strong
`SECRET_KEY`, `ANTHROPIC_API_KEY`, `ALLOWED_ORIGINS`, and the `POSTGRES_*` from the
plugin). Railway injects `PORT`, which the start script honours.

---

## Required environment variables

| Var | Required | Notes |
|-----|----------|-------|
| `APP_ENV` | yes | set to `production` (enables the secret guard) |
| `SECRET_KEY` | yes | long random string; JWTs depend on it |
| `POSTGRES_HOST/PORT/DB/USER/PASSWORD` | yes | from the managed database |
| `ALLOWED_ORIGINS` | recommended | your public URL (comma-separated for several) |
| `ANTHROPIC_API_KEY` | optional | enables real AI generation |
| `WHATSAPP_API_URL` / `WHATSAPP_PHONE_ID` / `WHATSAPP_ACCESS_TOKEN` | optional | prescription + check-in delivery |
| `WEB_CONCURRENCY` | optional | gunicorn workers (default 2) |

## Known limitations to plan for
- **Vector store is ephemeral.** The lean prod image uses a local file-backed vector
  store re-seeded on each deploy; runtime-indexed clinic cases are lost on redeploy
  (the source outcomes live in Postgres and can be re-indexed). For persistence,
  mount a disk at `/app/knowledge_base/_index`, or run **managed Qdrant** and set
  `QDRANT_HOST`/`QDRANT_PORT` (add `qdrant-client` + `sentence-transformers` back to
  `requirements-prod.txt` for real embeddings).
- **Auto-sending check-ins** needs Redis + the Celery worker (commented in
  `render.yaml`). Without it, due check-ins still show in the doctor's dashboard;
  or run `scripts/send_checkins.py` from a scheduled/cron job.
- **Voice intake (Whisper)** is excluded from the lean image.

## Local sanity check before deploying
```bash
# frontend build + backend serving it, same as production:
npm --prefix frontend run build
cd backend && FRONTEND_DIST=../frontend/dist SECRET_KEY=dev uvicorn app.main:app --app-dir . --port 8000
# open http://localhost:8000  → landing; /dashboard resolves; /api/v1/health returns JSON
```
