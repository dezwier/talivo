# Single Railway service serving:
# - talivo.org / www.talivo.org -> marketing-web
# - admin.talivo.org -> admin-web

FROM --platform=linux/amd64 node:20-alpine AS marketing-build
WORKDIR /app/marketing-web
COPY marketing-web/package.json marketing-web/package-lock.json ./
RUN npm ci
COPY marketing-web/ ./
ARG PUBLIC_API_BASE_URL
ENV PUBLIC_API_BASE_URL=${PUBLIC_API_BASE_URL}
RUN npm run build

FROM --platform=linux/amd64 node:20-alpine AS admin-build
WORKDIR /app/admin-web
COPY admin-web/package.json admin-web/package-lock.json ./
RUN npm ci
COPY admin-web/ ./
ARG VITE_API_CLIENT_KEY
ARG VITE_API_BASE_URL
ENV VITE_API_CLIENT_KEY=${VITE_API_CLIENT_KEY}
ENV VITE_API_BASE_URL=${VITE_API_BASE_URL}
RUN npm run build

FROM --platform=linux/amd64 nginx:alpine
COPY --from=marketing-build /app/marketing-web/dist /usr/share/nginx/marketing
COPY --from=admin-build /app/admin-web/dist /usr/share/nginx/admin
COPY deploy/railway-web/nginx.conf /etc/nginx/conf.d/default.conf
COPY deploy/railway-web/start.sh /start.sh
RUN chmod +x /start.sh

EXPOSE 80
CMD ["/start.sh"]
