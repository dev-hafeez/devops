# syntax=docker/dockerfile:1
# ---- Dependencies stage ----
FROM node:22-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

# ---- Runtime stage ----
FROM node:22-alpine AS runtime
# Patch OS packages so the Trivy CRITICAL gate passes between base-image releases
RUN apk upgrade --no-cache
ENV NODE_ENV=production \
    PORT=4000
WORKDIR /app
# wget is provided by busybox in alpine; no extra packages needed.
COPY --from=deps --chown=node:node /app/node_modules ./node_modules
COPY --chown=node:node package.json ./
COPY --chown=node:node src ./src
USER node
EXPOSE 4000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1:4000/health || exit 1
CMD ["node", "src/server.js"]
