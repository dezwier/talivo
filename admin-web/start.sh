#!/bin/sh
# Read PORT from environment variable (Railway provides this)
PORT=${PORT:-80}

sed -i "s/listen 80;/listen $PORT;/; s/listen \[::\]:80;/listen [::]:$PORT;/" /etc/nginx/conf.d/default.conf

exec nginx -g "daemon off;"
