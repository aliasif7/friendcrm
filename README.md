# Ember

Personal mobile CRM, formerly Friend CRM: track people you want to keep, remember why they matter, get nudged on a cadence, log reach-outs, and archive the rest. The display name is Ember. The iOS bundle id stays `com.friendcrm.friendCrm` and the Android package stays `com.friendcrm.friend_crm`.

**Stack:** Flutter (`apps/mobile`) · Node.js/TypeScript API (`services/api`) · PostgreSQL · FCM push · email/password JWT

Product specs live outside this repo (PRD + builder brief). This README is the runbook for local development.

---

## Repo layout

```
/
  apps/mobile/          # Flutter iOS + Android client
  services/api/         # Express REST API + due-notification worker
  docs/firebase-setup.md
  docs/testflight.md    # iOS TestFlight UI build (Ali checklist)
  docs/api-hosting.md   # Public API on Railway / Fly (no secrets)
  scripts/firebase-setup-checklist.sh
  scripts/ios-testflight-build.sh
  docker-compose.yml    # Optional local Postgres
  railway.toml          # Railway Dockerfile builder for the API
```

---

## Prerequisites

- Node.js 20+
- PostgreSQL 16+ (or Docker)
- Flutter 3.38+ (Dart 3.10+)
- For push on device: a **Friend CRM** Firebase project + Android/iOS app configs (optional for local UI work). See [`docs/firebase-setup.md`](docs/firebase-setup.md).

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
| `FIREBASE_PROJECT_ID` | No | Friend CRM Firebase project id; used with path or inline email/key |
| `GOOGLE_APPLICATION_CREDENTIALS` | No | Alias for service-account JSON path (common FCM layout) |
| `FIREBASE_CLIENT_EMAIL` / `FIREBASE_PRIVATE_KEY` | No | Inline creds (with `FIREBASE_PROJECT_ID`) |
| `WORKER_ENABLED` | No | Default `true` |
| `WORKER_INTERVAL_MS` | No | Default `900000` (15 min) |
| `EMBED_WORKER` | No | Default `true` — run worker inside API process |

See `services/api/.env.example` for a full template.

### MVP product rules (server)

- New contacts with a cadence and **no** `lastContactedAt` are **due immediately** (`nextDueAt = now`).
- **Snooze** (`POST /contacts/:id/snooze` with `days` 1|3|7) defers `nextDueAt` only — does **not** change `lastContactedAt`. Records a timeline event with `kind: snooze` (chart shows it; hello count does not rise). Never-contacted people leave Due/Overdue until the snooze ends. Home reach-out rows offer one-tap reached-out and defer.
- Warmth / Home buckets: Overdue (never contacted while due, or past due by ≥ one cadence), Due, Upcoming (within 3 days).
- One push per contact per due cycle (`NotificationLog` uniqueness on `contactId + dueCycleKey`).
- Optional **daily reminder** (`dailyReminderEnabled`, default off). When on, the worker sends one FCM push per local day at or after `dailyReminderTime` (`HH:MM`, default `09:00`) in the user's timezone. Delivery lands on the next worker tick (about 15 minutes by default).
- Account delete is an immediate cascade.

### Auth surface (`/v1`)

`POST /auth/signup` · `POST /auth/login` · `POST /auth/refresh` · `POST /auth/logout` · `POST /auth/forgot-password` · `POST /auth/reset-password` · `GET|PATCH|DELETE /me` · `POST /me/devices`

`PATCH /me` also accepts `dailyReminderEnabled` (boolean) and `dailyReminderTime` (`HH:MM`). Both are returned on the user object.

### Contacts surface

`GET|POST /contacts` · `GET|PATCH|DELETE /contacts/:id` · `POST .../archive|restore|reach-outs|snooze` · `GET .../reach-outs` · `GET /home`

---

## 3. Flutter app

```bash
cd apps/mobile
flutter pub get
```

### API base URL

Prefer `--dart-define-from-file=` (see `apps/mobile/config/`):

| Target | Config / URL |
|--------|----------------|
| iOS simulator | `config/dev.json` → `http://localhost:3000` |
| Android emulator | `config/dev.android-emulator.json` → `http://10.0.2.2:3000` |
| Physical device (LAN) | `--dart-define=API_BASE_URL=http://<lan-ip>:3000` |
| TestFlight / release | `config/release.json` → **public HTTPS** host (not localhost) |

Examples:

```bash
# iOS simulator
flutter run --dart-define-from-file=config/dev.json

# Android emulator
flutter run --dart-define-from-file=config/dev.android-emulator.json

# Physical device on LAN (dev only)
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000

# TestFlight IPA (requires public API — see docs/api-hosting.md + docs/testflight.md)
cp config/release.json.example config/release.json   # edit API_BASE_URL
./scripts/ios-testflight-build.sh
```

**TestFlight devices cannot reach localhost.** Host the API (Railway/Fly) or accept UI-only offline behavior.

### Screens

Bottom tabs: **Home · People · Settings**

Also: Welcome/Sign in, Sign up, Forgot/Reset password, Contact form, Contact detail (log reach-out, snooze, archive), Archive list.

### Push / FCM (new Friend CRM Firebase project)

Full runbook: [`docs/firebase-setup.md`](docs/firebase-setup.md).

Create a **dedicated** Firebase project for Friend CRM. Reuse only the existing Apple APNs `.p8` (Key ID + Team ID) under the new iOS app.

| Friend CRM app ID | Value |
|-------------------|--------|
| Android package | `com.friendcrm.friend_crm` |
| iOS bundle | `com.friendcrm.friendCrm` |

1. Firebase Console → **Add project** (Friend CRM) → register Android + iOS with the IDs above → download configs (gitignored; see `*.example` placeholders).
2. Cloud Messaging → upload existing APNs auth key for the Friend CRM iOS app.
3. Generate a **new** service account for this project; set `FIREBASE_SERVICE_ACCOUNT_PATH` / `_JSON`, or the compatible aliases `GOOGLE_APPLICATION_CREDENTIALS` / `FIREBASE_CLIENT_EMAIL`+`FIREBASE_PRIVATE_KEY`(+`FIREBASE_PROJECT_ID`). Helper: `./scripts/firebase-setup-checklist.sh`
4. In the app Settings screen, turn on **Gentle reminders** to request permission and `POST /me/devices`.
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

### TestFlight (iOS UI)

Full Ali checklist + secrets list: [`docs/testflight.md`](docs/testflight.md).  
Public API host (Railway preferred): [`docs/api-hosting.md`](docs/api-hosting.md).  
Bundle ID: `com.friendcrm.friendCrm`. Real `GoogleService-Info.plist` is **not** required for UI TestFlight, but CocoaPods **is**:

```bash
cd apps/mobile && flutter pub get && cd ios && pod install
open Runner.xcworkspace   # not .xcodeproj — fixes Module 'firebase_core' not found
```

---

## Blockers / not in this MVP build

| Item | Status |
|------|--------|
| FCM production credentials | Stubbed until Friend CRM Firebase project + service account + app configs are set (see `docs/firebase-setup.md`) |
| Transactional email (Resend/SMTP) | Stubbed to logs until env set |
| Sign in with Apple | Not built (PRD Should) |
| Sign in with Google | Not built (PRD Could) |
| Email verification gate | Not required for MVP |
| App Store / Play branding | Display name **Ember**; iOS bundle `com.friendcrm.friendCrm`; Android package `com.friendcrm.friend_crm` |
| Hosted staging/prod API | Scaffolded (`Dockerfile` + `railway.toml` + docs); Ali deploys with secrets in host UI |
| TestFlight upload | In-repo build/docs/Fastlane/CI skeleton; upload needs Ali’s Apple team + ASC API key |

---

## License

Private / all rights reserved unless otherwise noted by the repo owner.
