
# Multi-stage Docker build

FROM python:3.12-slim-bookworm AS builder

ENV PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /build

# Install dependencies separately for better caching
COPY app/requirements.txt .

RUN python -m pip install \
    --no-cache-dir \
    --prefix=/install \
    -r requirements.txt


# Production runtime stage
FROM python:3.12-slim-bookworm AS runtime

# RUN apt-get update && \
#     apt-get upgrade -y --no-install-recommends && \
#     apt-get clean && \
#     rm -rf /var/lib/apt/lists/*

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8080

WORKDIR /app

# Create non-root user
RUN groupadd --system --gid 10001 app && \
    useradd --system --uid 10001 \
    --gid app --home-dir /app app

# Copy dependencies from builder
COPY --from=builder /install /usr/local

# Copy application
COPY app/ ./
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod 0555 /usr/local/bin/entrypoint.sh && \
    chown -R app:app /app

USER 10001:10001

EXPOSE 8080

# Container health check
HEALTHCHECK --interval=30s \
    --timeout=3s \
    --start-period=10s \
    --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/health', timeout=2)"]

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]

# Production WSGI server
CMD ["gunicorn", "--bind=0.0.0.0:8080", "--workers=2", "--access-logfile=-", "--error-logfile=-", "app:app"]