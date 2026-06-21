#!/usr/bin/env bash
# Render one frame to out.webp
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f config.yaml ]]; then
  echo "ERROR: config.yaml is missing. Run: cp config-example.yaml config.yaml" >&2
  exit 1
fi

CG_KEY="$(yq -r '.coingecko_api_key // ""' config.yaml)"
[[ "$CG_KEY" == "null" ]] && CG_KEY=""

pixlet render main.star "coingecko_api_key=${CG_KEY}" -o out.webp
echo "Rendered: $PWD/out.webp"
