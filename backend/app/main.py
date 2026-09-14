"""
SUSTAIN — FastAPI application entry point.

In production this single app serves BOTH the JSON API (under /api) and the built
frontend SPA (same origin → no CORS, and deep links like /dashboard resolve on
refresh). Locally, if the frontend hasn't been built, SPA serving is skipped.
"""
import os
from pathlib import Path

from fastapi import FastAPI, Request, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles
from slowapi.errors import RateLimitExceeded
from slowapi import _rate_limit_exceeded_handler

from app.api.v1.routers import api_router
from app.core.config import settings
from app.core.rate_limit import limiter

app = FastAPI(
    title="SUSTAIN — Clinical Decision Support API",
    description="SUSTAIN: doctor-facing CDSS for AYUSH clinics. AI assists; the doctor decides.",
    version="2.0.0",
    docs_url="/api/docs",
    redoc_url="/api/redoc",
)

# Rate limiting (login brute-force protection).
app.state.limiter = limiter
app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(api_router, prefix="/api/v1")

# Schema is managed by Alembic migrations (`alembic upgrade head`), not create_all.


@app.get("/health")
async def health_check():
    return {"status": "ok", "service": "SUSTAIN"}


# ---- Serve the built frontend SPA (production), if present ----
_dist = Path(os.environ.get("FRONTEND_DIST", "frontend/dist"))
_index = _dist / "index.html"
if _index.exists():
    if (_dist / "assets").is_dir():
        app.mount("/assets", StaticFiles(directory=_dist / "assets"), name="assets")

    @app.get("/{full_path:path}")
    async def spa(full_path: str):
        # Unknown API/docs paths must 404 (JSON), not silently return the SPA.
        if full_path.startswith(("api", "health")):
            raise HTTPException(status_code=404, detail="Not found")
        # Serve a real static file if it exists (favicon, manifest, sw.js),
        # else index.html so client-side routes (/dashboard, /portal, …) resolve.
        candidate = _dist / full_path
        if full_path and candidate.is_file():
            return FileResponse(candidate)
        return FileResponse(_index)
