# Railway runs linux/amd64; explicit platform avoids multi-arch issues
FROM --platform=linux/amd64 ghcr.io/cirruslabs/flutter:stable AS build

WORKDIR /app

# Copy pubspec files
COPY pubspec.yaml pubspec.lock ./

# Get dependencies
RUN flutter pub get

# Copy source code
COPY . .

# Re-run pub get after full source is in place (COPY . . overwrites pubspec files)
RUN flutter pub get

# API key for production API (required; set API_CLIENT_KEY in Railway Variables)
ARG API_CLIENT_KEY
ENV API_CLIENT_KEY=${API_CLIENT_KEY}

# Populate assets/config/api_key.txt before build (see docs/development.md)
RUN chmod +x tool/prepare_api_key.sh && ./tool/prepare_api_key.sh

# Precache web artifacts (ensures Flutter web SDK is ready)
RUN flutter precache --web

# Build web app (renderer is configured in index.html for runtime selection)
RUN APP_VERSION=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml | tr -d ' ') \
 && flutter build web --release --dart-define=APP_VERSION=$APP_VERSION

# Serve with a simple HTTP server
FROM --platform=linux/amd64 nginx:alpine
COPY --from=build /app/build/web /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY start.sh /start.sh

RUN chmod +x /start.sh

EXPOSE 80
CMD ["/start.sh"]

