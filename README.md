# Friend CRM

Personal mobile CRM: track people you want to keep, remember why they matter, get nudged on a cadence, log reach-outs, and archive the rest.

**Stack:** Flutter (`apps/mobile`) · Node.js/TypeScript API (`services/api`) · PostgreSQL · FCM push · email/password JWT

Product specs live outside this repo (PRD + builder brief). This README is the runbook for local development.

---

## Repo layout

```
/
  apps/mobile/          # Flutter iOS + Android client
  services/api/         # Express REST API + due-notification worker
  docs/firebase-setup.md
  scripts/link-docalert-firebase-env.sh
  docker-compose.yml    # Optional local Postgres
```

---

## Prerequisites

- Node.js 20+
- PostgreSQL 16+ (or Docker)
- Flutter 3.38+ (Dart 3.10+)
- For push on device: same Firebase project as DocAlert + **new** Friend CRM Android/iOS apps + client config files (optional for local UI work). See [`docs/firebase-setup.md`](docs/firebase-setup.md).

---

## 1. Postgres

### Option A — Docker Compose

```bash
docker compose up -d postgres
```

Connection string:

```
postgresql://friendcrm:friendcrm@localhost:5432/friendcrm?schema=public
```

### Option B — Local Postgres

```bash
createuser friendcrm -P   # password: friendcrm
createdb friendcrm -O friendcrm
```

---

## 2. API

```bash
cd services/api
cp .env.example .env
npm install
npx prisma migrate dev
npm run dev
```

- API: `http://localhost:3000`
- Health: `GET /healthz`
- REST base: `/v1`

The API embeds the due-notification worker by default (`EMBED_WORKER=true`). To run the worker as a separate process:

```bash
# in .env
EMBED_WORKER=false

# terminal A
npm run dev

# terminal B
npm run dev:worker
```

Trigger the job manually in development (auth required):

```bash
curl -X POST http://localhost:3000/v1/admin/run-due-notifications \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

### Environment variables

| Variable | Required | Notes |
|----------|----------|-------|
| `DATABASE_URL` | Yes | Postgres connection string |
| `JWT_ACCESS_SECRET` | Yes | Long random string |
| `JWT_REFRESH_SECRET` | Yes | Long random string |
| `JWT_ACCESS_TTL` | No | Default `15m` |
| `JWT_REFRESH_TTL` | No | Default `30d` |
| `PORT` | No | Default `3000` |
| `CORS_ORIGIN` | No | Default `*` |
| `APP_RESET_URL` | No | Deep link base, default `friendcrm://reset-password` |
| `PUBLIC_API_URL` | No | Used in docs/logs |
| `SMTP_HOST` / `SMTP_PORT` / `SMTP_USER` / `SMTP_PASS` / `SMTP_FROM` | No | Password-reset email; **stubs to API logs** when unset |
| `RESEND_API_KEY` / `EMAIL_FROM` | No | Alternative to SMTP |
| `FIREBASE_SERVICE_ACCOUNT_PATH` | No | Path to FCM service account JSON; **push stubbed** when unset |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | No | Inline service account JSON instead of path |
| `FIREBASE_PROJECT_ID` | No | DocAlert-compatible; used with file path or inline email/key |
| `GOOGLE_APPLICATION_CREDENTIALS` | No | DocAlert-compatible alias for service-account JSON path |
| `FIREBASE_CLIENT_EMAIL` / `FIREBASE_PRIVATE_KEY` | No | DocAlert-compatible inline creds (with `FIREBASE_PROJECT_ID`) |
| `WORKER_ENABLED` | No | Default `true` |
| `WORKER_INTERVAL_MS` | No | Default `900000` (15 min) |
| `EMBED_WORKER` | No | Default `true` — run worker inside API process |

See `services/api/.env.example` for a full template.

### MVP product rules (server)

- New contacts with a cadence and **no** `lastContactedAt` are **due immediately** (`nextDueAt = now`).
- Warmth / Home buckets: Overdue (never contacted or past due by ≥ one cadence), Due, Upcoming (within 7 days).
- One push per contact per due cycle (`NotificationLog` uniqueness on `contactId + dueCycleKey`).
- Account delete is an immediate cascade.

### Auth surface (`/v1`)

`POST /auth/signup` · `POST /auth/login` · `POST /auth/refresh` · `POST /auth/logout` · `POST /auth/forgot-password` · `POST /auth/reset-password` · `GET|PATCH|DELETE /me` · `POST /me/devices`

### Contacts surface

`GET|POST /contacts` · `GET|PATCH|DELETE /contacts/:id` · `POST .../archive|restore|reach-outs|snooze` · `GET .../reach-outs` · `GET /home`

---

## 3. Flutter app

```bash
cd apps/mobile
flutter pub get
```

### API base URL

Pass `--dart-define=API_BASE_URL=...` when running:

| Target | Typical URL |
|--------|-------------|
| Android emulator | `http://10.0.2.2:3000` (default in code) |
| iOS simulator | `http://localhost:3000` |
| Physical device | `http://<your-lan-ip>:3000` |

Examples:

```bash
# Android emulator (default)
flutter run

# iOS simulator
flutter run --dart-define=API_BASE_URL=http://localhost:3000

# Physical device on LAN
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000
```

### Screens

Bottom tabs: **Home · Contacts · Settings**

Also: Welcome/Sign in, Sign up, Forgot/Reset password, Contact form, Contact detail (log reach-out, snooze, archive), Archive list.

### Push / FCM (reuse DocAlert Firebase)

Full runbook: [`docs/firebase-setup.md`](docs/firebase-setup.md).

**Reuse** DocAlert’s Firebase project + server service account. **Do not** copy DocAlert’s `google-services.json` / `GoogleService-Info.plist` (wrong package/bundle).

| Friend CRM app ID | Value |
|-------------------|--------|
| Android package | `com.friendcrm.friend_crm` |
| iOS bundle | `com.friendcrm.friendCrm` |

1. In Firebase Console (DocAlert project): register **new** Android + iOS apps with the IDs above; download configs into the paths in the setup doc (gitignored). Placeholders: `*.example` next to those paths.
2. For iOS, attach an APNs key under the Friend CRM iOS app’s Cloud Messaging settings.
3. Wire API creds — either Friend CRM native `FIREBASE_SERVICE_ACCOUNT_PATH` / `_JSON`, **or** DocAlert’s `GOOGLE_APPLICATION_CREDENTIALS` / `FIREBASE_CLIENT_EMAIL`+`FIREBASE_PRIVATE_KEY`(+`FIREBASE_PROJECT_ID`). Helper: `./scripts/link-docalert-firebase-env.sh --check`
4. In the app Settings screen, tap **Enable** to request permission and `POST /me/devices`.
5. `GET /healthz` reports `push.mode` as `firebase` or `stubbed`.

Without Firebase config, the app still runs; push registration no-ops, and the API worker logs stubbed notifications.

Password-reset deep link scheme: `friendcrm://reset-password?token=...` (wire associated domains / intent filters for production).

---

## 4. Smoke checklist

1. Sign up → create contact with monthly cadence → appears under Home **Overdue**.
2. Log reach-out → leaves Due/Overdue; `nextDueAt` advances by cadence (local day boundary).
3. Archive → hidden from Home/Active; Restore returns it.
4. `POST /me/devices` + due contact → worker writes `NotificationLog` (status `stubbed` without FCM creds).
5. Second user cannot `GET` first user’s contact by id (404).
6. Delete account → user + contacts gone.

---

## Blockers / not in this MVP build

| Item | Status |
|------|--------|
| FCM production credentials | Stubbed until DocAlert service account is wired + **new** Friend CRM app configs are downloaded (see `docs/firebase-setup.md`) |
| Transactional email (Resend/SMTP) | Stubbed to logs until env set |
| Sign in with Apple | Not built (PRD Should) |
| Sign in with Google | Not built (PRD Could) |
| Email verification gate | Not required for MVP |
| App Store / Play bundle IDs & branding | Working title **Friend CRM** / `com.friendcrm` |
| Hosted staging/prod deploy | Local/dev only in this PR |

---

## License

Private / all rights reserved unless otherwise noted by the repo owner.
