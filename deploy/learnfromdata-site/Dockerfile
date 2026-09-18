# Single Railway service for learnfromdata.ai:
# - /                -> learnfromdata-web (studio)
# - /talivo          -> studio Talivo product pages
# - /talivo/app      -> Talivo Flutter web
# - /talivo/admin    -> admin-web
# - /mesozoica       -> studio Mesozoica product pages
# - /mesozoica/app   -> reverse-proxy to Mesozoica Flutter web

FROM --platform=linux/amd64 ghcr.io/cirruslabs/flutter:stable AS talivo-web
WORKDIR /app

COPY app/pubspec.yaml app/pubspec.lock ./
RUN flutter pub get

COPY app/ ./
RUN flutter pub get

ARG API_CLIENT_KEY
ARG VITE_API_CLIENT_KEY

RUN chmod +x tool/prepare_api_key.sh \
 && API_CLIENT_KEY="${API_CLIENT_KEY:-${VITE_API_CLIENT_KEY:-}}" ./tool/prepare_api_key.sh

RUN flutter precache --web

RUN APP_VERSION=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml | tr -d ' ') \
 && flutter build web --release --base-href /talivo/app/ --dart-define=APP_VERSION=$APP_VERSION

FROM --platform=linux/amd64 node:20-alpine AS web-build
WORKDIR /app

ARG PUBLIC_API_BASE_URL=https://archipelago-production.up.railway.app
ARG VITE_API_CLIENT_KEY
ARG VITE_API_BASE_URL=https://archipelago-production.up.railway.app
ARG VITE_BASE_PATH=/talivo/admin/

ENV PUBLIC_API_BASE_URL=${PUBLIC_API_BASE_URL}
ENV VITE_API_CLIENT_KEY=${VITE_API_CLIENT_KEY}
ENV VITE_API_BASE_URL=${VITE_API_BASE_URL}
ENV VITE_BASE_PATH=${VITE_BASE_PATH}

COPY learnfromdata-web/package.json learnfromdata-web/package-lock.json learnfromdata-web/
RUN npm ci --prefix learnfromdata-web
COPY learnfromdata-web/ learnfromdata-web/
RUN npm run build --prefix learnfromdata-web

COPY admin-web/package.json admin-web/package-lock.json admin-web/
RUN npm ci --prefix admin-web
COPY admin-web/ admin-web/
COPY api/assets/images/languages/ admin-web/public/language-flags/
RUN npm run build --prefix admin-web

FROM --platform=linux/amd64 nginx:alpine
COPY --from=web-build /app/learnfromdata-web/dist /usr/share/nginx/html
COPY --from=web-build /app/admin-web/dist /usr/share/nginx/html/talivo/admin
COPY --from=talivo-web /app/build/web /usr/share/nginx/html/talivo/app
COPY deploy/learnfromdata-site/nginx.conf /etc/nginx/conf.d/default.conf
COPY deploy/learnfromdata-site/start.sh /start.sh
RUN chmod +x /start.sh

EXPOSE 80
CMD ["/start.sh"]
