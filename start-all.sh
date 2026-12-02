#!/usr/bin/env bash
# Starts Postgres, backend, analytics-service, ai-service, delivery-image-service and the frontend.
# Usage:  ./start-all.sh        (Ctrl+C stops everything except the Postgres container)
# Optional: put APP_LLM_ENABLED=true and APP_LLM_API_KEY=... in backend/.env for LLM invoice extraction.
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)"
PIDS=()
cleanup() { echo; echo "Stopping services..."; for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done; exit 0; }
trap cleanup INT TERM

need() { command -v "$1" >/dev/null 2>&1 || { echo "Missing required tool: $1"; exit 1; }; }
need docker; need mvn; need node; need npm; need python3

PY=python3; command -v python3 >/dev/null || PY=python

echo "==> PostgreSQL"
(cd "$ROOT" && docker compose up -d postgres) || exit 1
echo -n "Waiting for Postgres"
for _ in $(seq 1 30); do
  docker exec invoice-automation-system-supply-chain-db pg_isready -U postgres >/dev/null 2>&1 && break
  echo -n "."; sleep 1
done; echo

[ -f "$ROOT/backend/.env" ] && { set -a; . "$ROOT/backend/.env"; set +a; }

py_service() {  # $1=dir  $2=label
  local dir="$ROOT/$1"
  [ -d "$dir/.venv" ] || "$PY" -m venv "$dir/.venv"
  # shellcheck disable=SC1091
  . "$dir/.venv/bin/activate"
  pip install -q -r "$dir/requirements.txt"
  (cd "$dir" && python app.py) &
  PIDS+=($!)
  deactivate
  echo "==> $2 started"
}

echo "==> backend (8080)"
(cd "$ROOT/backend" && mvn -q spring-boot:run) & PIDS+=($!)

py_service analytics-service "analytics-service (5001)"
echo "Waiting for analytics-service before AI..."; sleep 5
py_service ai-service "ai-service (8001)"
py_service delivery-image-service "delivery-image-service (8010)"

echo "==> frontend (5173)"
(cd "$ROOT/frontend" && { [ -d node_modules ] || npm install; } && npm run dev) & PIDS+=($!)

echo
echo "Open http://localhost:5173  (Ctrl+C to stop)"
wait
