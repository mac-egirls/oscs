#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")" && pwd)"

echo "==> Building latex image..."
docker build -t oscs-latex -f "$REPO_ROOT/.devcontainer/Dockerfile" "$REPO_ROOT"

echo "==> Building PDFs with Docker..."
docker run --rm \
  --entrypoint bash \
  -v "$REPO_ROOT:/workspace" \
  -w /workspace \
  oscs-latex \
  scripts/build-pdfs.sh

echo "==> Starting Astro dev server..."
cd "$REPO_ROOT/site" && npm run dev
