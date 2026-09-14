# SUSTAIN — production image.
# One container: builds the frontend, then the FastAPI backend serves BOTH the
# API and the built SPA from the same origin (no CORS, deep links work).

# ---- Stage 1: build the frontend ----
FROM node:20-alpine AS frontend
WORKDIR /fe
COPY frontend/package*.json ./
RUN npm ci
COPY frontend/ ./
RUN npm run build

# ---- Stage 2: backend + serve the SPA ----
FROM python:3.11-slim
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    APP_ENV=production \
    FRONTEND_DIST=/app/frontend/dist \
    VECTOR_STORE_DIR=/app/knowledge_base/_index
WORKDIR /app

COPY backend/requirements-prod.txt ./backend/requirements-prod.txt
RUN pip install --no-cache-dir -r backend/requirements-prod.txt

COPY backend/ ./backend/
COPY scripts/ ./scripts/
COPY knowledge_base/ ./knowledge_base/
COPY --from=frontend /fe/dist ./frontend/dist

EXPOSE 8000
CMD ["sh", "scripts/start_prod.sh"]
