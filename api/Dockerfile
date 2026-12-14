# Pinned base image so system packages don't shift under the build.
FROM python:3.11-slim-bookworm

WORKDIR /app

# glibc gives each thread its own malloc arena and rarely hands freed memory back: the worker's
# flashcard export (Pillow on 8 threads, 30 MB PDFs) kept every peak, up to 1.2 GB for hours.
# Two arenas keep api, worker and worker-admin near what they use.
ENV MALLOC_ARENA_MAX=2

# Recent Playwright releases ship a Node driver that needs libatomic.so.1 just to run
# `playwright install`, before --with-deps can install anything. Install it first.
RUN apt-get update \
    && apt-get install -y --no-install-recommends libatomic1 \
    && rm -rf /var/lib/apt/lists/*

# Copy only requirements first for better caching
COPY requirements.txt constraints.txt ./
RUN pip install --no-cache-dir -r requirements.txt

# Playwright: install Chromium + deps for flashcard PDF export (print-to-PDF)
RUN playwright install --with-deps chromium

# Copy application code
COPY app/ ./app/
COPY alembic/ ./alembic/
COPY alembic.ini .
COPY migrate.sh .

# Copy assets directory (unnecessary files excluded via .dockerignore)
# This copies: the export fonts (EB Garamond, Nunito, Charis SIL, Noto, Tengwar) and language images
# Excludes: download scripts and README
COPY assets/ ./assets/

# Make migrate script executable
RUN chmod +x migrate.sh || true

# Run migrations and start server
CMD sh -c "alembic upgrade head && uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}"

