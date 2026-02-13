FROM ghcr.io/cirruslabs/flutter:stable AS build

WORKDIR /app

# Copy pubspec files
COPY pubspec.yaml pubspec.lock ./

# Get dependencies
RUN flutter pub get

# Copy source code
COPY . .

# API key for production API (required; pass via --build-arg API_CLIENT_KEY=...)
ARG API_CLIENT_KEY
ENV API_CLIENT_KEY=${API_CLIENT_KEY}

# Populate assets/config/api_key.txt before build (see docs/development.md)
RUN chmod +x tool/prepare_api_key.sh && ./tool/prepare_api_key.sh

# Build web app (renderer is configured in index.html for runtime selection)
RUN flutter build web --release

# Serve with a simple HTTP server
FROM nginx:alpine
COPY --from=build /app/build/web /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY start.sh /start.sh

RUN chmod +x /start.sh

EXPOSE 80
CMD ["/start.sh"]

