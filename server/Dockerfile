ARG NODE_IMAGE=node:24-alpine
FROM ${NODE_IMAGE} AS build
WORKDIR /app
COPY package*.json ./
RUN npm ci
COPY tsconfig.json ./
COPY src ./src
RUN npm run build && npm prune --omit=dev
FROM ${NODE_IMAGE}
ENV NODE_ENV=production PORT=8080 APP_MODE=self-hosted
WORKDIR /app
COPY --from=build --chown=node:node /app/package*.json ./
COPY --from=build --chown=node:node /app/node_modules ./node_modules
COPY --from=build --chown=node:node /app/dist ./dist
COPY --chown=node:node sql ./sql
COPY --chown=node:node admin ./admin
USER node
EXPOSE 8080
CMD ["node", "dist/index.js"]
