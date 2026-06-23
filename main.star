"""Crypto price ticker for Tidbyt — ADA (Cardano) and NIGHT (Midnight).

Sources prices from CoinGecko's free public API. Renders a two-frame
animation: ~5 seconds of ADA, ~5 seconds of NIGHT, each showing the symbol,
the current USD price, and the 24-hour percent change color-coded green/red.

See ./design-notes.md for layout rationale and CoinGecko coin-ID notes.
"""

load("render.star", "render")
load("http.star", "http")
load("encoding/json.star", "json")
load("schema.star", "schema")

# CoinGecko coin IDs. `midnight-3` is the Cardano-affiliated Midnight token
# (asset platform = cardano, github.com/midnightntwrk). There's an unrelated
# `midnight` coin on Polygon (a memecoin) with the same symbol — don't use it.
COIN_IDS = ["cardano", "midnight-3"]
COIN_SYMBOLS = {
    "cardano": "ADA",
    "midnight-3": "NIGHT",
}

CG_BASE = "https://api.coingecko.com/api/v3"
PRICE_TTL_S = 300  # 5 minutes — well under CoinGecko's free-tier rate cap

UP_COLOR = "#00C800"
DOWN_COLOR = "#FF3300"
NEUTRAL_COLOR = "#888888"
SYM_COLOR = "#FFFFFF"
PRICE_COLOR = "#FFFFFF"

def fetch_prices(api_key):
    """One CoinGecko call covers every configured coin. Uses /coins/markets
    instead of /simple/price because we need the 1-hour percentage change
    (price_change_percentage_1h_in_currency), which /simple/price omits."""
    url = "%s/coins/markets?vs_currency=usd&ids=%s&price_change_percentage=1h,24h" % (
        CG_BASE,
        ",".join(COIN_IDS),
    )
    headers = {}
    if api_key:
        # Demo (free) tier accepts this header on api.coingecko.com.
        headers["x-cg-demo-api-key"] = api_key
    print("[fetch] GET %s ttl=%d key=%s" % (url, PRICE_TTL_S, "set" if api_key else "unset"))
    r = http.get(url, ttl_seconds = PRICE_TTL_S, headers = headers)
    print("[fetch] CoinGecko HTTP=%d bytes=%d" % (r.status_code, len(r.body())))
    if r.status_code != 200:
        return {}
    # /coins/markets returns a JSON list; rekey by `id` for lookup.
    out = {}
    for item in (r.json() or []):
        cid = item.get("id")
        if cid:
            out[cid] = item
    print("[fetch] CoinGecko coins returned=%d ids=%s" % (len(out), list(out.keys())))
    return out

def _truncate_or_pad(frac, n):
    """Truncate or right-pad a decimal-fraction string to exactly n chars.
    Starlark has no while loop, so we use string multiplication for padding."""
    if len(frac) > n:
        return frac[:n]
    return frac + ("0" * (n - len(frac)))

def _format_price(p):
    """Compact USD price for the 64-px tile.
    Starlark's % operator doesn't support precision specifiers (no %.4f), so
    we format manually via str() + split(). 4 decimal places throughout so
    both rows have a predictable width budget — losing a couple of decimal
    digits on sub-cent prices is fine for at-a-glance display."""
    if p == None or p < 0:
        return "—"
    s = str(p)
    if "." not in s:
        s = s + ".0"
    parts = s.split(".", 1)
    return parts[0] + "." + _truncate_or_pad(parts[1], 4)

def _format_change(c):
    """Signed percent change with magnitude-scaled decimals: 3 below 1%, 2
    below 10%, 1 below 100%, 0 above. Trailing zeros are preserved so
    `+4.80%` stays as `+4.80%` (not stripped to `+4.8%`) and values in the
    same column line up visually. Sub-1% values keep all three decimals
    including any leading zeros (so `+0.671%` displays as-is). Starlark's
    `%` operator has no precision specifier, so the rounding is done by
    integer arithmetic."""
    if c == None:
        return "—"
    sign = "-" if c < 0 else "+"
    abs_c = c if c >= 0 else -c
    if abs_c < 1.0:
        dec, factor = 3, 1000
    elif abs_c < 10.0:
        dec, factor = 2, 100
    elif abs_c < 100.0:
        dec, factor = 1, 10
    else:
        dec, factor = 0, 1
    scaled = int(abs_c * factor + 0.5)
    if dec == 0:
        return sign + str(scaled) + "%"
    whole = scaled // factor
    frac = scaled - whole * factor
    return sign + str(whole) + "." + _truncate_or_pad(str(frac), dec) + "%"

def _change_color(c):
    if c == None:
        return NEUTRAL_COLOR
    if c >= 0:
        return UP_COLOR
    return DOWN_COLOR

def _symbol_price_row(symbol, price):
    """Rows 1 and 3: SYMBOL left, PRICE right. Both in white."""
    return render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [
            render.Text(symbol, color = SYM_COLOR, font = "tom-thumb"),
            render.Text(_format_price(price), color = PRICE_COLOR, font = "tom-thumb"),
        ],
    )

def _change_pair_row(change_1h, change_24h):
    """Rows 2 and 4: 1h change left, 24h change right. Position implies
    timeframe — left is the shorter window. Each value is colored
    independently by its own direction (green up, red down, grey missing),
    so a coin that pumped recently but is down on the day shows green on
    the left and red on the right."""
    return render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [
            render.Text(_format_change(change_1h),
                color = _change_color(change_1h), font = "tom-thumb"),
            render.Text(_format_change(change_24h),
                color = _change_color(change_24h), font = "tom-thumb"),
        ],
    )

def _coin_group(symbol, price, change_1h, change_24h):
    """Two rows per coin (symbol+price on top, changes on bottom), packed
    tight as a vertical group. The outer Column then uses space_around to
    give a bigger visual gap between coins than within each coin's pair."""
    return render.Column(
        cross_align = "stretch",
        children = [
            _symbol_price_row(symbol, price),
            _change_pair_row(change_1h, change_24h),
        ],
    )

def main(config):
    cg_key = config.get("coingecko_api_key", "")
    data = fetch_prices(cg_key)

    groups = []
    for coin_id in COIN_IDS:
        sym = COIN_SYMBOLS.get(coin_id, coin_id[:5].upper())
        info = data.get(coin_id) or {}
        price = info.get("current_price")
        ch_1h = info.get("price_change_percentage_1h_in_currency")
        ch_24h = info.get("price_change_percentage_24h_in_currency")
        print("[compute] %s price=%s ch_1h=%s ch_24h=%s" % (sym, price, ch_1h, ch_24h))
        groups.append(_coin_group(sym, price, ch_1h, ch_24h))

    if len(groups) == 0:
        print("[render] state=PRICES_NA (no coin data)")
        return render.Root(
            child = render.Box(
                color = "#222222",
                child = render.Text("PRICES N/A", color = "#FFFFFF", font = "tom-thumb"),
            ),
        )

    print("[render] groups=%d" % len(groups))

    return render.Root(
        child = render.Box(
            color = "#000000",
            child = render.Column(
                expanded = True,
                main_align = "space_around",
                children = groups,
            ),
        ),
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "coingecko_api_key",
                name = "CoinGecko Demo API key (optional)",
                desc = "Free demo key from coingecko.com/en/api/pricing — raises the rate limit. Blank uses the public free tier.",
                icon = "key",
            ),
        ],
    )
