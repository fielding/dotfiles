#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# SelvWallet — signups / active users from prod Neon (read-only, RLS
# "monitoring" mode). Hover toggles the popup; everything else refreshes.
# Wallet icon goes lime when someone signed up today, cyan when someone sent.
# Fees (swap fees from the DB + RipGuard lock fees from chain) are summed in SOL
# and shown in USD at a CoinGecko spot price cached for 10 min; without a price
# they fall back to ◎ SOL.
# ─────────────────────────────────────────────────────────────────────────────
source "$HOME/.config/sketchybar/colors.sh" 2>/dev/null

case "$SENDER" in
  mouse.entered) sketchybar --set selv popup.drawing=on;  exit 0 ;;
  mouse.exited|mouse.exited.global) sketchybar --set selv popup.drawing=off; exit 0 ;;
esac

PSQL=/opt/homebrew/bin/psql
JQ=/usr/bin/jq
TZ_NAME="$(readlink /etc/localtime | sed 's#.*/zoneinfo/##')"
DB_URL="$(security find-generic-password -a selvwallet -s selvwallet-prod-db -w 2>/dev/null)"

# SOL/USD spot, refreshed at most every 10 min; stale cache beats no price
PRICE_CACHE="$HOME/.cache/sketchybar_sol_usd"
if [ -z "$(find "$PRICE_CACHE" -mmin -10 2>/dev/null)" ]; then
  P="$(curl -s -m 5 'https://api.coingecko.com/api/v3/simple/price?ids=solana&vs_currencies=usd' \
       | $JQ -r '.solana.usd // empty' 2>/dev/null)"
  [ -n "$P" ] && mkdir -p "${PRICE_CACHE%/*}" && echo "$P" > "$PRICE_CACHE"
fi
SOL_USD="$(cat "$PRICE_CACHE" 2>/dev/null)"

# A ledger behind the chain still yields every fee it has; flag it, don't drop it
RG_JSON="$("$HOME/.config/sketchybar/plugins/selv_ripguard.sh")" && RG_NOTE="" || RG_NOTE=" · ripguard behind"
[ -n "$RG_JSON" ] || RG_JSON='[]'

JSON=""
if [ -n "$DB_URL" ]; then
  JSON="$(PGCONNECT_TIMEOUT=10 "$PSQL" "$DB_URL" -X -tAq -v ON_ERROR_STOP=1 \
          -v tz="${TZ_NAME:-UTC}" -v rg="$RG_JSON" -f "$HOME/.config/sketchybar/plugins/selv.sql" 2>/dev/null \
          | /usr/bin/grep '^{')"
fi

if [ -z "$JSON" ]; then
  sketchybar --set selv icon.color=$COLOR_RED label="—" \
             --set selv_act label="—" \
             --set selv_fee label="—" \
             --set selv.updated icon="error" label="DB unreachable $(date +%H:%M)"
  exit 0
fi

# Sparkline: scale each series to its own max (all-zero -> flat baseline)
# Money: $X.XX at spot price when we have one, else ◎ SOL to 4 places
read -r SU_TODAY ACT_TODAY FEE_TODAY <<<"$(echo "$JSON" | $JQ -r '"\(.su_today) \(.act_today) \(.fee_today)"')"
ROWS="$(echo "$JSON" | $JQ -r --arg p "${SOL_USD:-}" '
  def spark: (max) as $m
    | map(if $m == 0 then "▁" else ["▁","▂","▃","▄","▅","▆","▇","█"][(. * 7 / $m | floor)] end)
    | join("");
  def fixed($n): (pow(10; $n)) as $s | (. * $s | round) as $c
    | "\($c / $s | floor).\(($c % $s) | tostring | ("0" * ($n - length)) + .)";
  def sol: "◎" + fixed(4);
  def money: if $p == "" then sol else "$" + (. * ($p | tonumber) | fixed(2)) end;
  def fees: "\(money) · \(sol)";
  (.fee_today | money),
  (.fee_today | fees) + "  (yday \(.fee_yday | money))",
  (.fee_7 | fees),
  (.fee_30 | fees),
  (.fee_all | fees),
  "swaps \(.fee_swap | money) (\(.swap_n)) · ripguard \(.fee_rg | money) (\(.rg_n) locks)",
  "\(.fee_series | spark)  max \(.fee_series | max | money)",
  "+\(.su_today) new · \(.act_today) active · \(.tx_today) tx",
  "+\(.su_yday) new · \(.act_yday) active",
  "+\(.su_7) new · \(.act_7) active · \(.tx_7) tx",
  "+\(.su_30) new · \(.act_30) active · \(.tx_30) tx",
  "\(.users) users · \(.wallets) wallets · \(.senders) ever sent · \(.tx) tx",
  "\(.su_series | spark)  max \(.su_series | max)",
  "\(.act_series | spark)  max \(.act_series | max)"')"

{ read -r FEE_LABEL; read -r F_TODAY; read -r F_WEEK; read -r F_MONTH; read -r F_ALL; read -r F_SPLIT; read -r R_FEE;
  read -r R_TODAY; read -r R_YDAY; read -r R_WEEK; read -r R_MONTH; read -r R_ALL; read -r R_SU; read -r R_ACT; } <<<"$ROWS"

ICOL=$COLOR_FG_DIM
[ "$ACT_TODAY" -gt 0 ] 2>/dev/null && ICOL=$COLOR_CYAN
[ "$SU_TODAY" -gt 0 ] 2>/dev/null && ICOL=$COLOR_HUMAN
FCOL=$COLOR_FG_DIM
awk "BEGIN{exit !($FEE_TODAY > 0)}" && FCOL=$COLOR_GREEN
ACOL=$COLOR_FG_DIM
[ "$ACT_TODAY" -gt 0 ] 2>/dev/null && ACOL=$COLOR_CYAN

sketchybar --set selv            icon.color="$ICOL" label="+$SU_TODAY" \
           --set selv_act        icon.color="$ACOL" label="$ACT_TODAY" \
           --set selv_fee        label.color="$FCOL" label="$FEE_LABEL" \
           --set selv.today      icon="today"     label="$R_TODAY" \
           --set selv.yday       icon="yesterday" label="$R_YDAY" \
           --set selv.week       icon="7 days"    label="$R_WEEK" \
           --set selv.month      icon="30 days"   label="$R_MONTH" \
           --set selv.all        icon="all time"  label="$R_ALL" \
           --set selv.spark_su   icon="signups"   label="$R_SU" \
           --set selv.spark_act  icon="active"    label="$R_ACT" \
           --set selv.fee_today  icon="fees today" label="$F_TODAY" \
           --set selv.fee_week   icon="fees 7d"   label="$F_WEEK" \
           --set selv.fee_month  icon="fees 30d"  label="$F_MONTH" \
           --set selv.fee_all    icon="fees total" label="$F_ALL" \
           --set selv.fee_split  icon="fees from" label="$F_SPLIT" \
           --set selv.spark_fee  icon="fees"      label="$R_FEE" \
           --set selv.updated    icon="updated"   label="$(date +%H:%M) · sparklines 14d${SOL_USD:+ · SOL \$$SOL_USD}$RG_NOTE"
