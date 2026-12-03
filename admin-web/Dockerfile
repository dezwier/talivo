# Railway runs linux/amd64; explicit platform avoids multi-arch issues
FROM --platform=linux/amd64 node:20-alpine AS build

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY . .

# Flags live in public/language-flags/ (synced from api/assets via scripts/sync-language-flags.mjs).
RUN test -f public/language-flags/en.png || ( \
  echo "ERROR: public/language-flags/ missing. From repo root run: cd admin-web && npm run prebuild" && \
  exit 1 \
)

# Vite bakes VITE_* into the bundle at build time
ARG VITE_API_CLIENT_KEY
ARG VITE_API_BASE_URL
# Production is served at learnfromdata.ai/talivo/admin/ (proxied, prefix stripped).
ARG VITE_BASE_PATH=/
ENV VITE_API_CLIENT_KEY=${VITE_API_CLIENT_KEY}
ENV VITE_API_BASE_URL=${VITE_API_BASE_URL}
ENV VITE_BASE_PATH=${VITE_BASE_PATH}

RUN npm run build

RUN test -f dist/language-flags/en.png || ( \
  echo "ERROR: dist/language-flags/ missing after build" && \
  exit 1 \
)

FROM --platform=linux/amd64 nginx:alpine

COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY start.sh /start.sh

RUN chmod +x /start.sh

EXPOSE 80
CMD ["/start.sh"]
