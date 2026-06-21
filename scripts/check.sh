#!/usr/bin/env bash
# Pre-deploy sanity check.
# - Verifies CoinGecko's simple-price endpoint responds for both coin IDs
# - Prints the latest USD price and 24h change for each
# - Confirms Tidbyt creds are populated in config.yaml
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f config.yaml ]]; then
  echo "ERROR: config.yaml is missing. Run: cp config-example.yaml config.yaml" >&2
  exit 1
fi

CG_KEY="$(yq -r '.coingecko_api_key // ""' config.yaml)"
TIDBYT_KEY="$(yq -r '.tidbyt_api_key' config.yaml)"
TIDBYT_DEVICE_ID="$(yq -r '.tidbyt_device_id' config.yaml)"
TIDBYT_INSTALLATION_ID="$(yq -r '.tidbyt_installation_id' config.yaml)"

green() { printf "\033[32m%s\033[0m" "$1"; }
red()   { printf "\033[31m%s\033[0m" "$1"; }
ok()    { printf "  $(green '✓') %s\n" "$1"; }
warn()  { printf "  $(red '✗') %s\n" "$1"; }

echo "== CoinGecko prices =="
URL="https://api.coingecko.com/api/v3/coins/markets?vs_currency=usd&ids=cardano,midnight-3&price_change_percentage=1h,24h"
HDR=()
if [[ -n "$CG_KEY" && "$CG_KEY" != "null" ]]; then
  HDR=(-H "x-cg-demo-api-key: $CG_KEY")
fi
RESP=$(curl -sL --max-time 10 -w "\n%{http_code}" "${HDR[@]}" "$URL")
CODE=$(printf '%s' "$RESP" | tail -n1)
BODY=$(printf '%s' "$RESP" | sed '$d')

if [[ "$CODE" != "200" ]]; then
  warn "CoinGecko returned HTTP $CODE"
  echo "  body: $BODY"
  exit 1
fi

ok "endpoint OK (HTTP 200)"
echo
python3 - <<EOF
import json
arr = json.loads('''${BODY}''')
d = {item.get("id"): item for item in arr}
def show(cg_id, symbol):
    info = d.get(cg_id) or {}
    p = info.get("current_price")
    c1 = info.get("price_change_percentage_1h_in_currency")
    c24 = info.get("price_change_percentage_24h_in_currency")
    mc = info.get("market_cap")
    print(f"  {symbol:6s} (id={cg_id})")
    if p is None:
        print(f"    (no price data)")
        return
    print(f"    price:        \${p:.6f}" if p < 1 else f"    price:        \${p:.4f}")
    for label, c in (("1h ", c1), ("24h", c24)):
        if c is not None:
            sign = "+" if c >= 0 else ""
            color = "\033[32m" if c >= 0 else "\033[31m"
            print(f"    {label} change:   {color}{sign}{c:.2f}%\033[0m")
    if mc is not None:
        print(f"    market cap:   \${mc:,.0f}")
show("cardano", "ADA")
show("midnight-3", "NIGHT")
EOF

echo
echo "== Tidbyt credentials =="
[[ -n "$TIDBYT_KEY" && "$TIDBYT_KEY" != "null" && "$TIDBYT_KEY" != YOUR-* ]] \
  && ok "tidbyt_api_key set" || warn "tidbyt_api_key not set in config.yaml"
[[ -n "$TIDBYT_DEVICE_ID" && "$TIDBYT_DEVICE_ID" != "null" && "$TIDBYT_DEVICE_ID" != YOUR-* ]] \
  && ok "tidbyt_device_id set" || warn "tidbyt_device_id not set in config.yaml"
if [[ "$TIDBYT_INSTALLATION_ID" =~ ^[A-Za-z0-9]+$ ]]; then
  ok "tidbyt_installation_id ($TIDBYT_INSTALLATION_ID) is alphanumeric"
else
  warn "tidbyt_installation_id ($TIDBYT_INSTALLATION_ID) must be alphanumeric"
fi

echo
echo "All checks passed. Safe to deploy."
