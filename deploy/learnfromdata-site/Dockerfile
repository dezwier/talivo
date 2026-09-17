# Single Railway service for learnfromdata.ai:
# - /                -> learnfromdata-web (studio)
# - /talivo          -> marketing-web
# - /talivo/admin    -> admin-web
# - /mesozoica       -> studio pages

FROM --platform=linux/amd64 node:20-alpine AS web-build
WORKDIR /app

ARG PUBLIC_API_BASE_URL=https://archipelago-production.up.railway.app
ARG PUBLIC_BASE_PATH=/talivo
ARG PUBLIC_SITE_URL=https://learnfromdata.ai
ARG VITE_API_CLIENT_KEY
ARG VITE_API_BASE_URL=https://archipelago-production.up.railway.app
ARG VITE_BASE_PATH=/talivo/admin/

ENV PUBLIC_API_BASE_URL=${PUBLIC_API_BASE_URL}
ENV PUBLIC_BASE_PATH=${PUBLIC_BASE_PATH}
ENV PUBLIC_SITE_URL=${PUBLIC_SITE_URL}
ENV VITE_API_CLIENT_KEY=${VITE_API_CLIENT_KEY}
ENV VITE_API_BASE_URL=${VITE_API_BASE_URL}
ENV VITE_BASE_PATH=${VITE_BASE_PATH}

COPY learnfromdata-web/package.json learnfromdata-web/package-lock.json learnfromdata-web/
RUN npm ci --prefix learnfromdata-web
COPY learnfromdata-web/ learnfromdata-web/
RUN npm run build --prefix learnfromdata-web

COPY marketing-web/package.json marketing-web/package-lock.json marketing-web/
RUN npm ci --prefix marketing-web
COPY marketing-web/ marketing-web/
COPY app/docs/policies app/docs/policies
COPY app/assets/images/app_logo_transparant.png app/assets/images/app_logo_transparant.png
COPY app/assets/images/export_flashcards_banner.png app/assets/images/export_flashcards_banner.png
RUN npm run build --prefix marketing-web

COPY admin-web/package.json admin-web/package-lock.json admin-web/
RUN npm ci --prefix admin-web
COPY admin-web/ admin-web/
COPY api/assets/images/languages/ admin-web/public/language-flags/
RUN npm run build --prefix admin-web

FROM --platform=linux/amd64 nginx:alpine
COPY --from=web-build /app/learnfromdata-web/dist /usr/share/nginx/html
COPY --from=web-build /app/marketing-web/dist /usr/share/nginx/html/talivo
COPY --from=web-build /app/admin-web/dist /usr/share/nginx/html/talivo/admin
COPY deploy/learnfromdata-site/nginx.conf /etc/nginx/conf.d/default.conf
COPY deploy/learnfromdata-site/start.sh /start.sh
RUN chmod +x /start.sh

EXPOSE 80
CMD ["/start.sh"]
