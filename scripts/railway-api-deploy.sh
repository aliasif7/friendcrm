#!/usr/bin/env bash
# Deploy Friend CRM API to Railway via CLI when RAILWAY_TOKEN is available.
# Never prints secret values. Prefer docs/api-hosting.md click-path if token is unset.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ -z "${RAILWAY_TOKEN:-}" ]]; then
  echo "RAILWAY_TOKEN is not set in this environment."
  echo "Add it under Cursor Cloud Agent environment secrets, or use the Railway dashboard click-path in docs/api-hosting.md."
  exit 2
fi

echo "RAILWAY_TOKEN is present (value not printed)."
echo "Using repo root Dockerfile path services/api/Dockerfile + railway.toml"

npx --yes @railway/cli@latest whoami
npx --yes @railway/cli@latest status || true

# Link / deploy against the already-created Railway project when linked.
# If the project is not linked yet, create via dashboard first (Postgres + service),
# then: npx @railway/cli link  (interactive) OR set RAILWAY_PROJECT_ID / RAILWAY_SERVICE_ID.
if [[ -n "${RAILWAY_PROJECT_ID:-}" ]]; then
  echo "RAILWAY_PROJECT_ID is set."
fi

npx --yes @railway/cli@latest up --detach --path-as-root || {
  echo "railway up failed. Ensure the GitHub service exists, Postgres is linked,"
  echo "Variables (DATABASE_URL, JWT_*) are set in Railway, then retry or finish via dashboard."
  exit 1
}

echo "Deploy requested. Smoke with: curl -sS \"\$PUBLIC_API_URL/healthz\""
