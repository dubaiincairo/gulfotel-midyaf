# Midyaf menu bot. Node runs the TypeScript files directly (type stripping); no runtime dependencies.
FROM node:22.22.0-alpine
WORKDIR /app
ENV NODE_ENV=production
COPY package.json ./
COPY src ./src
RUN mkdir -p /data && chown node:node /data
USER node
EXPOSE 3100
HEALTHCHECK --interval=30s --timeout=5s CMD wget -qO- http://127.0.0.1:3100/health || exit 1
CMD ["node", "src/main.ts"]
