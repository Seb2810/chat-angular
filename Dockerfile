
# ==========================================
# ETAPE 1 : BUILD
# ==========================================
FROM node:22.23.5-bookworm-slim AS build

WORKDIR /app

RUN apt-get update \
    && apt-get install -y --no-install-recommends openssl ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g pnpm@12.11.2

COPY package.json pnpm-lock.yaml pnpm-workspace.yaml .npmrc ./

RUN pnpm install --frozen-lockfile

COPY . .

# Génération du client Prisma pour Linux
RUN DATABASE_URL="postgresql://ci:ci@localhost:5432/ci" \
    pnpm run prisma:generate

# Compilation Angular SSR
RUN JWT_SECRET="build-only-secret-not-for-production" \
    JWT_REFRESH_SECRET="build-only-refresh-secret-not-for-production" \
    DATABASE_URL="postgresql://ci:ci@localhost:5432/ci" \
    pnpm run build


# ==========================================
# ETAPE 2 : DEPENDANCES PRODUCTION
# ==========================================
FROM build AS production-deps

RUN pnpm prune --prod


# ==========================================
# ETAPE 3 : PRODUCTION
# ==========================================
FROM node:22.23.5-bookworm-slim AS production

WORKDIR /app

RUN apt-get update \
   && apt-get install -y --no-install-recommends \
        openssl \
        ca-certificates \
        zlib1g \
        libpam0g \
    && rm -rf /var/lib/apt/lists/* \
    && rm -rf /usr/local/lib/node_modules/npm \
    && rm -f /usr/local/bin/npm /usr/local/bin/npx

ENV NODE_ENV=production

# Dépendances uniquement de production
COPY --from=production-deps /app/node_modules ./node_modules

# Application compilée
COPY --from=build /app/package.json ./
COPY --from=build /app/dist ./dist
COPY --from=build /app/prisma ./prisma

EXPOSE 4000

CMD ["node", "dist/myproject-srr/server/server.mjs"]
