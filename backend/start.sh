#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

if [ ! -d ".venv" ]; then
  python3 -m venv .venv
fi

.venv/bin/pip install --upgrade -r requirements.txt
echo "Starting Dev Splitter Companion Engine on http://0.0.0.0:8787 ..."
.venv/bin/uvicorn server:app --host 0.0.0.0 --port 8787
