#!/bin/sh
# Read PORT from environment variable (Railway provides this)
PORT=${PORT:-80}

# Generate nginx config with dynamic PORT
cat > /etc/nginx/conf.d/default.conf <<EOF
server {
    listen $PORT;
    server_name _;
    root /usr/share/nginx/html;
    index index.html;

    location / {
        try_files \$uri \$uri/ /index.html;
    }
}
EOF

# Start nginx
exec nginx -g "daemon off;"

