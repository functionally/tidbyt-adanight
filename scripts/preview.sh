#!/usr/bin/env bash
# Local browser preview.
#
# Pixlet serve binds to 127.0.0.1 by default; override with PIXLET_HOST=0.0.0.0
# if the browser is outside this host (e.g., podman/distrobox). pixlet v0.34's
# /legacy route accepts config as URL query string, so we can pre-fill the
# CoinGecko key and skip the schema form.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f config.yaml ]]; then
  echo "ERROR: config.yaml is missing. Run: cp config-example.yaml config.yaml" >&2
  exit 1
fi

CG_KEY="$(yq -r '.coingecko_api_key // ""' config.yaml)"

PORT="${PIXLET_PORT:-8080}"
HOST="${PIXLET_HOST:-127.0.0.1}"
BROWSER_HOST="${PIXLET_BROWSER_HOST:-localhost}"

# URL-encode the CG key in case it has reserved chars.
URL_KEY=""
if [[ -n "$CG_KEY" && "$CG_KEY" != "null" ]]; then
  URL_KEY="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$CG_KEY")"
fi

cat <<EOF

Pixlet serving on ${HOST}:${PORT}. Hot-reloads on main.star changes.

Open ONE of these URLs in your browser:

  Pre-filled preview (recommended):
    http://${BROWSER_HOST}:${PORT}/legacy?coingecko_api_key=${URL_KEY}

  Raw rendered frame as WebP:
    http://${BROWSER_HOST}:${PORT}/api/v1/preview.webp?coingecko_api_key=${URL_KEY}

  React SPA (schema form):
    http://${BROWSER_HOST}:${PORT}/

Ctrl-C to stop.

EOF

exec pixlet serve -i "${HOST}" -p "${PORT}" main.star
