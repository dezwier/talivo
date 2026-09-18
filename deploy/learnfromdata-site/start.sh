#!/bin/sh
# Railway provides PORT; nginx config defaults to 80.
PORT=${PORT:-80}

sed -i "s/listen 80;/listen $PORT;/g" /etc/nginx/conf.d/default.conf

# Bake the Mesozoica Flutter origin at boot. No trailing slash so
# /mesozoica/app/... is forwarded to the upstream unchanged.
UPSTREAM="${MESOZOICA_APP_UPSTREAM:-http://127.0.0.1:9}"
UPSTREAM="${UPSTREAM%/}"
sed -i "s|__MESOZOICA_APP_UPSTREAM__|$UPSTREAM|g" /etc/nginx/conf.d/default.conf

exec nginx -g "daemon off;"
