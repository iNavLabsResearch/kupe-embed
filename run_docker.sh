#!/usr/bin/env bash
# Vyakyarth Embedding API — Docker helper (mirrors milli_ai_backend/run_docker.sh style)

set -euo pipefail

IMAGE_NAME="${IMAGE_NAME:-vyakyarth-embedding-api}"
IMAGE_TAG="${IMAGE_TAG:-latest}"
FULL_IMAGE_NAME="${IMAGE_NAME}:${IMAGE_TAG}"
CONTAINER_NAME="${CONTAINER_NAME:-vyakyarth-embedding-api}"
PORT="${PORT:-5069}"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

usage() {
  echo -e "${BLUE}Vyakyarth Embedding API — Docker${NC}"
  echo ""
  echo "Usage: $0 [command]"
  echo ""
  echo "Commands:"
  echo "  build       Build image (docker build)"
  echo "  up          docker compose up -d (--build)"
  echo "  down        docker compose down"
  echo "  run         Build image and docker run on port PORT (default ${PORT})"
  echo "  start       docker start CONTAINER_NAME"
  echo "  stop        docker stop CONTAINER_NAME"
  echo "  restart     docker restart CONTAINER_NAME"
  echo "  status      Container status + /health probe"
  echo "  logs [N]    Follow logs (optional: rolling tail N lines, e.g. $0 logs 200)"
  echo "  shell       docker exec bash (if bash exists; else sh)"
  echo "  clean       Remove container and local image tag"
  echo "  help        This help"
  echo ""
  echo "Environment / args:"
  echo "  PORT=${PORT}  CONTAINER_NAME=${CONTAINER_NAME}"
  echo "  Place HF_TOKEN in a .env file next to docker-compose.yml (see .env.example)."
  echo ""
}

check_docker() {
  if ! docker info >/dev/null 2>&1; then
    echo -e "${RED}Docker is not running.${NC}" >&2
    exit 1
  fi
}

build_image() {
  echo -e "${BLUE}Building ${FULL_IMAGE_NAME}...${NC}"
  docker build -t "${FULL_IMAGE_NAME}" .
  echo -e "${GREEN}Built ${FULL_IMAGE_NAME}${NC}"
}

compose_up() {
  echo -e "${BLUE}docker compose up -d --build${NC}"
  HOST_PORT="${PORT}" docker compose up -d --build
}

compose_down() {
  docker compose down
}

run_standalone() {
  if docker ps -a --format '{{.Names}}' | grep -qx "${CONTAINER_NAME}"; then
    echo -e "${YELLOW}Removing existing container ${CONTAINER_NAME}${NC}"
    docker rm -f "${CONTAINER_NAME}" >/dev/null
  fi
  echo -e "${BLUE}Starting ${CONTAINER_NAME} on :${PORT}${NC}"

  HF_TOKEN_ENV=()
  if [[ -n "${HF_TOKEN:-}" ]]; then
    HF_TOKEN_ENV=(-e "HF_TOKEN=${HF_TOKEN}" -e "HUGGING_FACE_HUB_TOKEN=${HF_TOKEN}")
  fi

  docker run -d \
    --name "${CONTAINER_NAME}" \
    -p "${PORT}:5069" \
    "${HF_TOKEN_ENV[@]}" \
    -v vyakyarth_embedding_hf_cache:/cache/huggingface \
    --restart unless-stopped \
    "${FULL_IMAGE_NAME}"

  echo -e "${GREEN}http://localhost:${PORT}/health${NC}"
}

start_c() {
  docker start "${CONTAINER_NAME}"
}

stop_c() {
  docker stop "${CONTAINER_NAME}" 2>/dev/null || true
}

restart_c() {
  docker restart "${CONTAINER_NAME}"
}

status_c() {
  docker ps -a --filter "name=^${CONTAINER_NAME}$" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" || true
  echo ""
  if curl -fsS "http://127.0.0.1:${PORT}/health" 2>/dev/null; then
    echo ""
    echo -e "${GREEN}/health OK${NC}"
  else
    echo -e "${YELLOW}/health not reachable on port ${PORT} (container may still be downloading model).${NC}"
  fi
}

logs_c() {
  local n="${1:-}"
  if [[ -n "${n}" ]]; then
    docker logs -f --tail "${n}" "${CONTAINER_NAME}"
  else
    docker logs -f "${CONTAINER_NAME}"
  fi
}

shell_c() {
  docker exec -it "${CONTAINER_NAME}" /bin/bash 2>/dev/null || docker exec -it "${CONTAINER_NAME}" /bin/sh
}

clean_c() {
  docker rm -f "${CONTAINER_NAME}" 2>/dev/null || true
  docker rmi "${FULL_IMAGE_NAME}" 2>/dev/null || true
  echo -e "${GREEN}Removed container (if any) and image tag ${FULL_IMAGE_NAME}${NC}"
}

check_docker
cmd="${1:-help}"
case "${cmd}" in
  build) build_image ;;
  up) compose_up ;;
  down) compose_down ;;
  run)
    build_image
    run_standalone
    ;;
  start) start_c ;;
  stop) stop_c ;;
  restart) restart_c ;;
  status) status_c ;;
  logs)
    shift
    logs_c "$@"
    ;;
  shell) shell_c ;;
  clean) clean_c ;;
  help|--help|-h) usage ;;
  *)
    echo -e "${RED}Unknown command: ${cmd}${NC}" >&2
    usage
    exit 1
    ;;
esac
