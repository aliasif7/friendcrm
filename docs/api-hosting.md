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
| [`railway.toml`](../railway.toml) | Dockerfile builder + `/healthz` healthcheck |
| [`services/api/.env.example`](../services/api/.env.example) | Env names only |

### Exact click-path (Ali)

1. Open [https://railway.app](https://railway.app) → sign in with GitHub.
2. **New Project** → **Deploy from GitHub repo** → select **`aliasif7/friendcrm`**.
3. **+ New** → **Database** → **Add PostgreSQL**. Wait until healthy.
4. Select the **GitHub-deployed** API service (not Postgres).
5. **Settings** → **Source**:
   - Repo: `aliasif7/friendcrm`
   - Branch: `main` (or this PR’s branch while testing)
   - **Root Directory**: leave **empty** (monorepo root — required for `railway.toml`)
6. **Settings** → **Build**:
   - **Builder**: Dockerfile
   - **Dockerfile path**: `services/api/Dockerfile`
7. **Settings** → **Deploy** → **Custom Start Command**: **leave empty** (image `CMD` already migrates + starts).
8. **Settings** → **Networking** → **Generate Domain** → copy the HTTPS URL.
9. **Variables** on the API service (never commit these):

| Variable | Required | Notes |
|----------|----------|-------|
| `DATABASE_URL` | **Yes** | Variable Reference → Postgres → `DATABASE_URL` |
| `JWT_ACCESS_SECRET` | **Yes** | `openssl rand -base64 48` |
| `JWT_REFRESH_SECRET` | **Yes** | Different from access secret |
| `NODE_ENV` | Recommended | `production` |
| `CORS_ORIGIN` | Recommended | `*` for early mobile testing |
| `PUBLIC_API_URL` | Recommended | Same as the Railway HTTPS domain |
| `PORT` | No | Railway injects automatically |
| `EMBED_WORKER` | No | Default `true` |
| Firebase / SMTP vars | No | Leave unset → push/email stay stubbed |

10. Deploy → green.
11. Smoke: `GET https://<domain>/healthz` → `{ "ok": true, "push": { "mode": "stubbed" }, ... }`.
12. Point mobile release config at that URL (see [`testflight.md`](./testflight.md)).

### Minimal production set

```text
NODE_ENV=production
DATABASE_URL=${{Postgres.DATABASE_URL}}
JWT_ACCESS_SECRET=<openssl rand -base64 48>
JWT_REFRESH_SECRET=<openssl rand -base64 48>
CORS_ORIGIN=*
PUBLIC_API_URL=https://<your-railway-domain>
```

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
| Build can’t find Dockerfile | Root Directory empty; path `services/api/Dockerfile` |
| Boot fails on `npm start` | Clear Custom Start Command; use image `CMD` |
| Migrate errors | Postgres linked; `DATABASE_URL` on API service |
| Healthz down | Wrong `PORT` binding — API listens on `0.0.0.0` |
| App on TestFlight can’t login | `API_BASE_URL` in the IPA must be this HTTPS host, not localhost |

Do **not** commit `.env`, service-account JSON, or real JWT secrets.
