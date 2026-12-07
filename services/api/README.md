# Friend CRM API

Node.js + TypeScript REST API and due-notification worker.

## Quick start

```bash
cp .env.example .env
# edit DATABASE_URL / JWT secrets as needed

npm install
npx prisma migrate dev
npm run dev
```

API listens on `http://localhost:3000`. Health: `GET /healthz`.

Run the worker alone (if not embedding via `EMBED_WORKER=true`):

```bash
npm run dev:worker
```

## Scripts

| Script | Purpose |
|--------|---------|
| `npm run dev` | API + embedded worker |
| `npm run dev:worker` | Worker process only |
| `npm run prisma:migrate:dev` | Create/apply migrations |
| `npm run db:push` | Push schema without migration files |
| `npm run typecheck` | `tsc --noEmit` |

## Auth

Email/password with JWT access + opaque refresh tokens. Password reset emails stub to logs unless SMTP/Resend is configured.
