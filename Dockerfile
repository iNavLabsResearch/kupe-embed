# syntax=docker/dockerfile:1

FROM python:3.11-slim-bookworm

LABEL org.opencontainers.image.title="Vyakyarth Embedding API" \
      org.opencontainers.image.description="CPU FastAPI embedding service (krutrim-ai-labs/Vyakyarth)"

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_NO_CACHE_DIR=1 \
    HF_HOME=/cache/huggingface \
    TRANSFORMERS_CACHE=/cache/huggingface \
    TOKENIZERS_PARALLELISM=false \
    UVICORN_HOST=0.0.0.0 \
    UVICORN_PORT=5069

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    libgomp1 \
    tini \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid 1000 app \
    && useradd --uid 1000 --gid app --shell /bin/false --create-home --home-dir /home/app app \
    && mkdir -p /cache/huggingface \
    && chown -R app:app /cache /home/app

WORKDIR /app

COPY requirements.txt .
RUN pip install --upgrade pip setuptools wheel \
    && pip install torch --index-url https://download.pytorch.org/whl/cpu \
    && pip install -r requirements.txt

COPY app ./app

USER app
EXPOSE 5069

HEALTHCHECK --interval=30s --timeout=15s --start-period=300s --retries=3 \
    CMD curl -fsS http://127.0.0.1:5069/health || exit 1

ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "5069", "--workers", "1", "--proxy-headers"]
