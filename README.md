# Vyakyarth embedding API (CPU, FastAPI)

FastAPI service that loads **[krutrim-ai-labs/Vyakyarth](https://huggingface.co/krutrim-ai-labs/Vyakyarth)** once at startup and serves **768-dimensional** sentence embeddings over HTTP. The model is on the order of **hundreds of millions of parameters** (not a 270B-class language model); it is a compact sentence-transformer suited to CPU deployment.

CPU-oriented behavior is inspired by Intel’s guidance on fast CPU embedding stacks ([Hugging Face: CPU optimized embeddings with Optimum Intel](https://huggingface.co/blog/intel-fast-embedding)): this image uses **PyTorch CPU wheels**, thread caps via `TORCH_NUM_THREADS`, and optional **`USE_IPEX`** if you extend the image with Intel Extension for PyTorch on supported Intel hosts. Pre-quantized Intel Hub models (for example `Intel/bge-*-int8-static`) are a different path; Vyakyarth is loaded here via **Sentence Transformers** as published on the Hub.

## Security: Hugging Face token

- Put your token in a **`.env`** file next to `docker-compose.yml` (see **`.env.example`**). Docker Compose reads `.env` automatically for variable substitution.
- **Do not commit real tokens** to git. If a token was shared in chat or logs, **rotate it** in your Hugging Face account settings.

## Quick start (Docker Compose)

```bash
cd vyakyarth_embedding_api
cp .env.example .env
# Edit .env: set HF_TOKEN=...

./run_docker.sh up
# API: http://localhost:5069
```

Helper script (same style as `milli_ai_backend/run_docker.sh`):

| Command | Description |
|--------|-------------|
| `./run_docker.sh build` | Build image |
| `./run_docker.sh up` | `docker compose up -d --build` (port from `HOST_PORT` / default **5069**) |
| `./run_docker.sh down` | Stop stack |
| `./run_docker.sh run` | `docker build` + `docker run` on `PORT` (default **5069**) |
| `./run_docker.sh status` | Container + `/health` |
| `./run_docker.sh logs 200` | Follow logs, last 200 lines |
| `./run_docker.sh stop` / `start` / `restart` | Container lifecycle |
| `./run_docker.sh clean` | Remove container + local image tag |

Override port for Compose:

```bash
HOST_PORT=5069 ./run_docker.sh up
```

## API

### `GET /health`

Returns process status and whether the model finished loading.

**Example**

```bash
curl -sS http://127.0.0.1:5069/health | jq .
```

**Example response**

```json
{
  "status": "ok",
  "model_loaded": true,
  "model_id": "krutrim-ai-labs/Vyakyarth",
  "device": "cpu"
}
```

### `POST /embed`

Request body: JSON with a single string field **`input`** (non-empty).

**Example**

```bash
curl -sS http://127.0.0.1:5069/embed \
  -H "Content-Type: application/json" \
  -d '{"input":"मैं अपने दोस्त से मिला"}' | jq .
```

**Example response (truncated)**

```json
{
  "embedding": [0.0123, -0.0456, "..."],
  "dimension": 768,
  "model_id": "krutrim-ai-labs/Vyakyarth"
}
```

**Pretty-print only dimension (no huge vector)**

```bash
curl -sS http://127.0.0.1:5069/embed \
  -H "Content-Type: application/json" \
  -d '{"input":"Hello world"}' | jq '{dimension, model_id}'
```

### `GET /`

Minimal service index (links to `/docs`, `/health`, `POST /embed`).

## Environment variables

| Variable | Purpose |
|----------|---------|
| `HF_TOKEN` / `HUGGING_FACE_HUB_TOKEN` | Hugging Face Hub auth (recommended for this model) |
| `EMBEDDING_MODEL_ID` | Default `krutrim-ai-labs/Vyakyarth` |
| `TORCH_NUM_THREADS` | Optional cap on PyTorch intra-op threads |
| `USE_IPEX` | Set to `1` only if you install **Intel Extension for PyTorch** in the image and run on a compatible Intel CPU stack |

## Local development (without Docker)

```bash
cd vyakyarth_embedding_api
python -m venv .venv
source .venv/bin/activate
pip install torch --index-url https://download.pytorch.org/whl/cpu
pip install -r requirements.txt
export HF_TOKEN=...   # if required
uvicorn app.main:app --host 0.0.0.0 --port 5069
```

Interactive docs: `http://127.0.0.1:5069/docs`

## Notes

- **First start** can take several minutes while the model is downloaded into the named volume `huggingface_cache` (Compose) or `vyakyarth_embedding_hf_cache` (`./run_docker.sh run`).
- **RAM**: plan for **several GB** of memory for the model and PyTorch overhead.
- **Workers**: the container runs **one** Uvicorn worker so the model stays resident once; scale-out = multiple containers.
# kupe-embed
