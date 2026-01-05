#!/bin/sh
# Read PORT from environment variable (Railway provides this)
PORT=${PORT:-80}

# Update nginx config to use the PORT
sed -i "s/listen 80;/listen $PORT;/" /etc/nginx/conf.d/default.conf

# Start nginx
exec nginx -g "daemon off;"

