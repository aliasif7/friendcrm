# Friend CRM API — production image for Railway / Fly / local docker run.
# Build from the monorepo ROOT (Railway default when Root Directory is empty):
#   docker build -f services/api/Dockerfile -t friendcrm-api .
#
# Do not commit secrets; pass JWT / DATABASE_URL at runtime.

FROM node:20-bookworm-slim AS deps
WORKDIR /app

RUN apt-get update \
  && apt-get install -y --no-install-recommends openssl ca-certificates \
  && rm -rf /var/lib/apt/lists/*

COPY services/api/package.json services/api/package-lock.json ./
RUN npm ci

FROM node:20-bookworm-slim AS build
WORKDIR /app

RUN apt-get update \
  && apt-get install -y --no-install-recommends openssl ca-certificates \
  && rm -rf /var/lib/apt/lists/*

COPY --from=deps /app/node_modules ./node_modules
COPY services/api/package.json services/api/package-lock.json services/api/tsconfig.json ./
COPY services/api/prisma ./prisma
COPY services/api/src ./src

RUN npx prisma generate && npm run build

FROM node:20-bookworm-slim AS runner
WORKDIR /app

ENV NODE_ENV=production

RUN apt-get update \
  && apt-get install -y --no-install-recommends openssl ca-certificates \
  && rm -rf /var/lib/apt/lists/*

# prisma is a production dependency so `migrate deploy` works without downloading at boot.
COPY services/api/package.json services/api/package-lock.json ./
RUN npm ci --omit=dev

COPY --from=build /app/node_modules/.prisma ./node_modules/.prisma
COPY --from=build /app/node_modules/@prisma ./node_modules/@prisma
COPY --from=build /app/dist ./dist
COPY services/api/prisma ./prisma

# Railway / Fly inject PORT; server binds 0.0.0.0 in src/index.ts
EXPOSE 3000

# Apply Prisma migrations, then start API (+ embedded worker by default)
CMD ["sh", "-c", "npx prisma migrate deploy && node dist/index.js"]
