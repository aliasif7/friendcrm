# Ember API

Node.js + TypeScript REST API and due-notification worker.

## Module map

| Path | Role |
|------|------|
| `src/routes/auth.ts` | Signup, login, refresh, logout, password reset |
| `src/routes/me.ts` | Profile, hard account delete, device push token upsert |
| `src/routes/contacts.ts` | CRUD, archive/restore, reach-outs, snooze |
| `src/routes/home.ts` | Overdue / Due / Upcoming buckets |
| `src/routes/app.ts` | Public `GET /v1/app/version` (min build / update URL) |
| `src/lib/cadence.ts` | `nextDueAt`, warmth, home buckets, cadence presets |
| `src/jobs/dueNotifications.ts` | Idempotent due pushes (`NotificationLog`) |
| `src/jobs/dailyReminders.ts` | Optional once-a-day reminder via the same FCM send path |
| `src/lib/dailyReminder.ts` | Local-time window for the daily reminder |
| `src/services/push.ts` | FCM send or stub when credentials missing |
| `src/services/serialize.ts` | Public camelCase JSON DTOs |

All contact/home/me routes require `Authorization: Bearer <access>`. Base path: `/v1`.

## Cadence, warmth, push rules

Documented in code headers on `src/lib/cadence.ts` and `src/jobs/dueNotifications.ts`. Short form:

- `cadenceDays` null → no reminders; Home lists under `warm` (no silent omissions).
- Cadence + no `lastContactedAt` → `nextDueAt = now` (due immediately).
- Snooze moves `nextDueAt` forward only (no `lastContactedAt` change) and writes a `kind=snooze` timeline event (not counted as a hello); never-contacted contacts leave the overdue bucket while snoozed.
- Warmth ≠ Home: warmth has no `upcoming`; Home uses `upcoming` for due within 3 days.
- Overdue = past due by ≥ one full cadence, or never contacted while still due.
- Worker: one push per `(contactId, nextDueAt ISO)` cycle; title `Time to reach out to {name}`; payload `{ contactId }` only (no full notes).
- `mutedUntil` is respected by the worker but has **no mute API in MVP** (Could).
- Account delete is **hard cascade**; `users.deleted_at` is unused in MVP.

## Quick start

```bash
cp .env.example .env
# edit DATABASE_URL / JWT secrets as needed

npm install
npx prisma migrate dev
npm run dev
```

API listens on `http://localhost:3000`. Health: `GET /healthz` (includes `push.mode`: `firebase` | `stubbed`, plus `minIosBuildNumber` / `minAndroidBuildNumber`).

Force-update older mobile builds: set `MIN_IOS_BUILD_NUMBER` (and optionally `MIN_ANDROID_BUILD_NUMBER`) to the oldest allowed `pubspec` build (`+N`). Clients call `GET /v1/app/version` (no auth). See [`docs/testflight.md`](../../docs/testflight.md).

Run the worker alone (if not embedding via `EMBED_WORKER=true`):

```bash
npm run dev:worker
```

In non-production, any authenticated user can trigger the job:

```bash
curl -X POST http://localhost:3000/v1/admin/run-due-notifications \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

## Scripts

| Script | Purpose |
|--------|---------|
| `npm run dev` | API + embedded worker |
| `npm run dev:worker` | Worker process only |
| `npm run prisma:migrate:dev` | Create/apply migrations |
| `npm run db:push` | Push schema without migration files |
| `npm run typecheck` | `tsc --noEmit` |
| `npm run test:cadence` | Cadence / warmth / home-bucket unit checks |
| `npm run test:daily-reminder` | Daily reminder time-window checks |
| `npm run test:push-credentials` | Firebase credential resolution checks |
| `npm run test:app-version` | Force-update version payload checks |

Auth: email/password with JWT access + opaque refresh tokens. Password reset emails stub to logs unless SMTP/Resend is configured. FCM setup: repo `docs/firebase-setup.md`.

## Hosting (public URL for TestFlight)

The process binds `0.0.0.0:$PORT`. Production image: `services/api/Dockerfile` (build from repo root). Railway/Fly click-path without secrets: [`docs/api-hosting.md`](../../docs/api-hosting.md).
