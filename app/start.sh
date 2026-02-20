#!/bin/sh
# Read PORT from environment variable (Railway provides this)
PORT=${PORT:-80}

# Use the image's nginx.conf but replace listen port (default.conf was copied from nginx.conf in Dockerfile)
sed -i "s/listen 80;/listen $PORT;/" /etc/nginx/conf.d/default.conf

# Start nginx
exec nginx -g "daemon off;"

