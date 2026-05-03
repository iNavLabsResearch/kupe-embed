"""FastAPI service: Vyakyarth embeddings on CPU with model loaded at startup."""

from __future__ import annotations

import logging
import os
from contextlib import asynccontextmanager
from typing import Any

import torch
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field
from sentence_transformers import SentenceTransformer

logger = logging.getLogger(__name__)

DEFAULT_MODEL_ID = os.getenv(
    "EMBEDDING_MODEL_ID",
    "krutrim-ai-labs/Vyakyarth",
)


def _configure_cpu_runtime() -> None:
    """Tune PyTorch for CPU inference (throughput/latency tradeoffs via env)."""
    os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")
    try:
        n = int(os.getenv("TORCH_NUM_THREADS", str(os.cpu_count() or 1)))
        torch.set_num_threads(max(1, n))
        interop = os.getenv("TORCH_NUM_INTEROP_THREADS")
        if interop:
            torch.set_num_interop_threads(max(1, int(interop)))
    except (TypeError, ValueError):
        torch.set_num_threads(max(1, os.cpu_count() or 1))

    # Optional: Intel Extension for PyTorch (Linux x86_64 / Intel hardware).
    if os.getenv("USE_IPEX", "").lower() in ("1", "true", "yes"):
        try:
            import intel_extension_for_pytorch as ipex  # noqa: F401

            logger.info("USE_IPEX=1: IPEX is importable; apply stack-specific tuning on host if needed.")
        except ImportError:
            logger.warning("USE_IPEX=1 but intel_extension_for_pytorch is not installed; ignoring.")


class EmbedRequest(BaseModel):
    input: str = Field(..., min_length=1, description="Text to embed.")


class EmbedResponse(BaseModel):
    embedding: list[float]
    dimension: int
    model_id: str


class HealthResponse(BaseModel):
    status: str
    model_loaded: bool
    model_id: str
    device: str


_model: SentenceTransformer | None = None
_model_id_loaded: str = ""


def _load_model() -> None:
    global _model, _model_id_loaded
    _configure_cpu_runtime()
    mid = DEFAULT_MODEL_ID
    logger.info("Loading embedding model %s on CPU (this runs once at startup)...", mid)
    _model = SentenceTransformer(mid, device="cpu")
    _model_id_loaded = mid
    _model.eval()
    logger.info("Model loaded: %s", mid)


@asynccontextmanager
async def lifespan(app: FastAPI):
    _load_model()
    yield
    global _model
    _model = None


app = FastAPI(
    title="Vyakyarth Embedding API",
    description="CPU embedding service using krutrim-ai-labs/Vyakyarth; model is loaded at process startup.",
    version="1.0.0",
    lifespan=lifespan,
)


@app.get("/health", response_model=HealthResponse)
def health() -> HealthResponse:
    ok = _model is not None
    return HealthResponse(
        status="ok" if ok else "degraded",
        model_loaded=ok,
        model_id=_model_id_loaded or DEFAULT_MODEL_ID,
        device="cpu",
    )


@app.post("/embed", response_model=EmbedResponse)
def embed(body: EmbedRequest) -> EmbedResponse:
    if _model is None:
        raise HTTPException(status_code=503, detail="Model is not loaded.")

    text = body.input.strip()
    if not text:
        raise HTTPException(status_code=400, detail="Field 'input' must not be empty.")

    with torch.inference_mode():
        vec = _model.encode(
            text,
            convert_to_numpy=True,
            show_progress_bar=False,
        )

    emb = vec.tolist() if hasattr(vec, "tolist") else list(vec)
    if not isinstance(emb[0], float):
        emb = [float(x) for x in emb]

    return EmbedResponse(
        embedding=emb,
        dimension=len(emb),
        model_id=_model_id_loaded,
    )


@app.get("/")
def root() -> dict[str, Any]:
    return {
        "service": "vyakyarth-embedding-api",
        "docs": "/docs",
        "health": "/health",
        "embed": "POST /embed",
    }
