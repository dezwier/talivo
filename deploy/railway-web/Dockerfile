# Single Railway service serving:
# - talivo.org / www.talivo.org -> marketing-web
# - admin.talivo.org -> admin-web

FROM --platform=linux/amd64 node:20-alpine AS web-build
WORKDIR /app
ARG PUBLIC_API_BASE_URL
ARG VITE_API_CLIENT_KEY
ARG VITE_API_BASE_URL
ENV PUBLIC_API_BASE_URL=${PUBLIC_API_BASE_URL}
ENV VITE_API_CLIENT_KEY=${VITE_API_CLIENT_KEY}
ENV VITE_API_BASE_URL=${VITE_API_BASE_URL}

COPY marketing-web/package.json marketing-web/package-lock.json marketing-web/
RUN npm ci --prefix marketing-web
COPY marketing-web/ marketing-web/
# Marketing docs page reads canonical policy markdown from app/docs/policies.
COPY app/docs/policies app/docs/policies
# Marketing page images sourced from canonical app assets.
COPY app/assets/images/app_logo_transparant.png app/assets/images/app_logo_transparant.png
COPY app/assets/images/export_flashcards_banner.png app/assets/images/export_flashcards_banner.png
RUN npm run build --prefix marketing-web

COPY admin-web/package.json admin-web/package-lock.json admin-web/
RUN npm ci --prefix admin-web
COPY admin-web/ admin-web/
COPY api/assets/images/languages/ admin-web/public/language-flags/
RUN npm run build --prefix admin-web

FROM --platform=linux/amd64 nginx:alpine
COPY --from=web-build /app/marketing-web/dist /usr/share/nginx/marketing
COPY --from=web-build /app/admin-web/dist /usr/share/nginx/admin
COPY deploy/railway-web/nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80
CMD ["/bin/sh", "-c", "PORT=${PORT:-80}; sed -i \"s/listen 80;/listen ${PORT};/g\" /etc/nginx/conf.d/default.conf; nginx -g 'daemon off;'"]
