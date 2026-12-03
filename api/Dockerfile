# Pinned base image so system packages don't shift under the build.
FROM python:3.11-slim-bookworm

WORKDIR /app

# Recent Playwright releases ship a Node driver that needs libatomic.so.1 just to run
# `playwright install`, before --with-deps can install anything. Install it first.
RUN apt-get update \
    && apt-get install -y --no-install-recommends libatomic1 \
    && rm -rf /var/lib/apt/lists/*

# Copy only requirements first for better caching
COPY requirements.txt constraints.txt ./
RUN pip install --no-cache-dir -r requirements.txt -c constraints.txt

# Playwright: install Chromium + deps for flashcard PDF export (print-to-PDF)
RUN playwright install --with-deps chromium

# Copy application code
COPY app/ ./app/
COPY alembic/ ./alembic/
COPY alembic.ini .
COPY migrate.sh .

# Copy assets directory (unnecessary files excluded via .dockerignore)
# This copies: Noto fonts, 2 TT Ramillas fonts (Medium & Light), and language images
# Excludes: download scripts, README, and 7 unused TT Ramillas font variants
COPY assets/ ./assets/

# Make migrate script executable
RUN chmod +x migrate.sh || true

# Run migrations and start server
CMD sh -c "alembic upgrade head && uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}"

