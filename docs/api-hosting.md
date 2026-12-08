# Host a public Friend CRM API (Railway / Fly)

TestFlight devices **cannot** reach `localhost`, `127.0.0.1`, or the Android emulator alias `10.0.2.2`. For UI testing with real auth/contacts, host the API on a public HTTPS URL, then bake it into the iOS build:

```bash
# apps/mobile/config/release.json
{ "APP_ENV": "release", "API_BASE_URL": "https://<your-domain>" }
```

This guide scaffolds deploy **without committing secrets** (DocAlert-style Railway layout adapted to Friend CRM’s Prisma API).

Push / FCM can stay stubbed on the server — UI TestFlight does not require Firebase.

---

## Prefer Railway (first public host)

Pattern mirrors DocAlert’s `docs/railway-deploy.md` + root `railway.toml`, but paths are Friend CRM’s:

| File | Role |
|------|------|
| [`services/api/Dockerfile`](../services/api/Dockerfile) | Node 20 image: `prisma migrate deploy` → `node dist/index.js` |
| [`railway.toml`](../railway.toml) / [`railway.json`](../railway.json) | Force **Dockerfile** builder (not Railpack) + path + `/healthz` |
| [`.dockerignore`](../.dockerignore) | Keeps build context lean |
| [`services/api/.env.example`](../services/api/.env.example) | Env names only |

### Fix failed Railpack deploy (Ali — do this first)

If deploy logs show **Railpack** on the **repo root** (often triggered by a `main` merge that predates this PR’s Dockerfile), the service is on the wrong builder/branch. Fix in the Railway dashboard:

1. Open the project → select the **API** service (not Postgres).
2. **Settings** → **Source**
   - **Repo**: `aliasif7/friendcrm`
   - **Branch**: `cursor/testflight-ui-build-44b2` (PR #5 — has Dockerfile + `railway.toml`; do **not** stay on `main` until PR #5 merges)
   - **Root Directory**: leave **blank** (empty). `/` is also OK. Do **not** set `services/api` (breaks monorepo-root `COPY` paths and config-as-code).
3. **Settings** → **Build**
   - **Builder**: **Dockerfile** (switch away from **Railpack** / Nixpacks)
   - **Dockerfile path**: `services/api/Dockerfile` (exact string, no leading `./` required)
4. **Settings** → **Deploy**
   - **Custom Start Command**: **clear / leave empty** (image `CMD` runs migrate + server)
5. **Variables** (recommended belt-and-suspenders): add  
   `RAILWAY_DOCKERFILE_PATH` = `services/api/Dockerfile`
6. Click **Deploy** / **Redeploy** (manual redeploy after saving Settings).
7. Build logs must say Dockerfile / `Using detected Dockerfile` (or equivalent) — **not** Railpack.

`railway.toml` / `railway.json` on this branch also set `builder = "DOCKERFILE"` and `dockerfilePath = "services/api/Dockerfile"` so config-as-code reinforces the UI.

### Exact click-path (Ali) — new project when no agent token

1. Open [https://railway.app](https://railway.app) → sign in with GitHub (`aliasif7`).
2. **New Project** → **Deploy from GitHub repo** → select **`aliasif7/friendcrm`**.
   - If Railway asks for GitHub App access, grant **`aliasif7/friendcrm`**.
3. **+ New** → **Database** → **Add PostgreSQL**. Wait until the plugin is **Healthy**.
4. Select the **GitHub-deployed** API service (not Postgres). Rename it e.g. `friendcrm-api` if you want.
5. **Settings** → **Source**:
   - Repo: `aliasif7/friendcrm`
   - Branch: **`cursor/testflight-ui-build-44b2`** until PR #5 merges (then `main`)
   - **Root Directory**: leave **empty** / blank (or `/`) — monorepo root
6. **Settings** → **Build**:
   - **Builder**: **Dockerfile** (not Railpack)
   - **Dockerfile path**: `services/api/Dockerfile`
7. **Settings** → **Deploy** → **Custom Start Command**: **leave empty** (image `CMD` already migrates + starts).
8. **Settings** → **Networking** → **Generate Domain** → copy the HTTPS URL (e.g. `https://….up.railway.app`).
9. **Variables** on the API service (Railway UI → **Variables**). Paste / generate these **only in Railway** — never in chat, git, or screenshots:

| Variable | Required | What Ali pastes / selects |
|----------|----------|---------------------------|
| `DATABASE_URL` | **Yes** | **Add variable** → **Add reference** → Postgres plugin → `DATABASE_URL` (do not type a password) |
| `JWT_ACCESS_SECRET` | **Yes** | Output of local `openssl rand -base64 48` |
| `JWT_REFRESH_SECRET` | **Yes** | A **second**, different `openssl rand -base64 48` |
| `RAILWAY_DOCKERFILE_PATH` | Recommended | `services/api/Dockerfile` (forces Dockerfile even if UI flickers to Railpack) |
| `NODE_ENV` | Recommended | `production` |
| `CORS_ORIGIN` | Recommended | `*` for early mobile testing |
| `PUBLIC_API_URL` | Recommended | Exact HTTPS origin from step 8 (no trailing slash) |
| `PORT` | No | Railway injects automatically |
| `EMBED_WORKER` | No | Default `true` |
| Firebase / SMTP vars | No | Leave unset → push/email stay stubbed |

10. **Redeploy** → wait for green + healthcheck.
11. Smoke (from any machine):

    ```bash
    curl -sS https://<your-domain>/healthz
    # expect: {"ok":true,"service":"friendcrm-api","push":{"mode":"stubbed"}}
    ```

12. Point mobile release config at that URL (see [`testflight.md`](./testflight.md)), bump build number, Archive / upload.

### Minimal production set (Railway Variables editor)

```text
NODE_ENV=production
DATABASE_URL=${{Postgres.DATABASE_URL}}
JWT_ACCESS_SECRET=<openssl rand -base64 48>
JWT_REFRESH_SECRET=<openssl rand -base64 48>
CORS_ORIGIN=*
PUBLIC_API_URL=https://<your-railway-domain>
```

### Optional: agent / CLI deploy (`RAILWAY_TOKEN`)

Cloud agents **cannot** finish a CLI deploy without Ali’s token. Prefer the click-path above.

If you want an agent to finish deploy next time:

1. Railway → **Account Settings** → **Tokens** → create a token with project deploy access.
2. Add secret name **`RAILWAY_TOKEN`** on the Cursor Cloud Agent environment:  
   [Friend CRM environment](https://cursor.com/dashboard/cloud-agents/environments/e/ddb3a4a1-f279-11f1-b7dd-16e7ca6d3c6c) → Secrets (do **not** paste the value into chat).
3. Re-run the Railway deploy agent; it will use `npx @railway/cli` + `scripts/railway-api-deploy.sh`.

Helper (no secrets printed):

```bash
# After RAILWAY_TOKEN is in the environment, from repo root:
./scripts/railway-api-deploy.sh
```

### After the HTTPS URL is live

1. Confirm `GET /healthz` returns `ok: true`.
2. Write `apps/mobile/config/release.json` (normally gitignored):

   ```json
   {
     "APP_ENV": "release",
     "API_BASE_URL": "https://<your-railway-domain>"
   }
   ```

   A **public** Railway `*.up.railway.app` origin is fine to commit if the team wants it in-repo (`git add -f apps/mobile/config/release.json`). Never commit JWT/DB secrets there — only `APP_ENV` + `API_BASE_URL`.
3. Bump `apps/mobile/pubspec.yaml` build number (`1.0.0+N`) before the next TestFlight IPA.
4. Rebuild / upload per [`testflight.md`](./testflight.md).

### Local Docker check (optional)

```bash
docker build -f services/api/Dockerfile -t friendcrm-api .
docker run --rm -p 3000:3000 \
  -e DATABASE_URL=postgres://… \
  -e JWT_ACCESS_SECRET="$(openssl rand -base64 48)" \
  -e JWT_REFRESH_SECRET="$(openssl rand -base64 48)" \
  -e NODE_ENV=production \
  friendcrm-api
```

---

## Optional: Fly.io

Copy [`fly.toml.example`](../fly.toml.example) → `fly.toml`, create an app + Postgres, then:

```bash
fly secrets set \
  DATABASE_URL=… \
  JWT_ACCESS_SECRET=… \
  JWT_REFRESH_SECRET=… \
  NODE_ENV=production \
  PUBLIC_API_URL=https://<app>.fly.dev
fly deploy
```

Prefer Railway unless you already operate Fly.

---

## Troubleshooting

| Symptom | Check |
|---------|--------|
| **Railpack** builds the **repo root** | Wrong builder/branch. See **Fix failed Railpack deploy** above: Builder = **Dockerfile**, path `services/api/Dockerfile`, branch `cursor/testflight-ui-build-44b2`, then Redeploy |
| Build can’t find Dockerfile | Root Directory blank (not `services/api`); path `services/api/Dockerfile`; optional var `RAILWAY_DOCKERFILE_PATH` |
| Boot fails on `npm start` / missing `prisma` | Clear Custom Start Command; use image `CMD`; `prisma` must be a **production** dependency |
| Migrate errors | Postgres linked; `DATABASE_URL` reference on API service |
| Healthz down | Wrong `PORT` binding — API listens on `0.0.0.0`; wait for migrate |
| App on TestFlight can’t login | `API_BASE_URL` in the IPA must be this HTTPS host, not localhost / `api.friendcrm.invalid` |

Do **not** commit `.env`, service-account JSON, or real JWT secrets.
