# Garuda API

FastAPI modular monolith for the four Flutter apps. Contract: `../docs/api-db/README.md`.
Database: Supabase Postgres, schema owned by `migrations/` (never by SQLAlchemy `create_all`).

## Local setup (uv)

```bash
uv sync                       # creates .venv from uv.lock (Python 3.13)
cp .env.example .env

# Option A: everything in Docker (Postgres 15 + Redis + migrate + API + worker)
docker compose up --build     # API on http://localhost:8000, docs on /docs

# Option B: only Postgres/Redis in Docker, API on the host with reload
docker compose up -d postgres redis
uv run alembic upgrade head
uv run uvicorn app.main:app --reload
uv run arq app.workers.worker.WorkerSettings   # second terminal
```

In local mode the OTP is printed to the API log (`DEV OTP for ...`).

## Tests and lint

```bash
uv run pytest                 # unit tests always run; integration tests skip without a DB
# integration: a migrated throwaway DB + Redis db 15
TEST_DATABASE_URL=postgresql+asyncpg://postgres:postgres@localhost:5432/garuda_test uv run pytest
uv run ruff check . && uv run ruff format --check .
```

## Production (Supabase)

1. `.env.prod`: `ENVIRONMENT=production`, `DATABASE_URL` = Supabase **transaction pooler** (port 6543),
   `MIGRATION_DATABASE_URL` = **direct** connection (port 5432), a random `JWT_SECRET`, `CORS_ORIGINS`.
2. In Supabase, enable RLS on all `public` tables with no policies. Only the backend (table owner) can read them, and the public anon key can't.
3. `docker compose -f docker-compose.prod.yml run --rm api alembic upgrade head`
4. `docker compose -f docker-compose.prod.yml up -d --build` (put TLS certs in `./certs`).

## Layout rules

- `app/core/`: shared plumbing only (config, DB, Redis, security, errors, rate limit).
- `app/modules/<area>/`: `router.py` (HTTP) → `service.py` (business rules) → `repository.py` (SQL).
- New schema change: `uv run alembic revision -m "..."` and write SQL in `upgrade()`.

## Status

Done: auth (#1–8), addresses (#9–12), admin users (#48–49), WebSocket order channel, worker.
Next: restaurants, menu, orders, riders, admin approvals. Each module's `router.py` lists its endpoints.
