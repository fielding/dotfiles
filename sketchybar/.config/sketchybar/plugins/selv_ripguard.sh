#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# RipGuard broker fees earned inside SelvWallet, read from chain because the app
# never writes them to the DB. Each in-app Sablier lock skims 0.5% as wSOL into
# the governed treasury's token account (ripguard-core/solana/config.ts), so a
# fee is a positive treasury wSOL delta in a tx that invokes the Sablier lockup
# program. The treasury's own unwraps/withdrawals never touch Sablier.
#
# Prints [{"t":<unix>,"lamports":<n>},...] for every fee seen. Signatures go in
# a TSV ledger so a refresh only fetches what's new; appended oldest-first, so
# a run cut short by the public RPC's rate limit resumes where it stopped.
# Exits 1 when the ledger is behind the chain.
# ─────────────────────────────────────────────────────────────────────────────
set -o pipefail

RPC=https://api.mainnet-beta.solana.com
TREASURY=G5RPWJbxS4GqWeDPoj9CRwEJAjWoZ1D9ENGyJ7MgGBi6
SABLIER=4EauRKrNErKfsR4XetEZJNmvACGHbHnHV4R5dvJuqupC
WSOL=So11111111111111111111111111111111111111112
LEDGER="$HOME/.cache/sketchybar_ripguard.tsv"
LOCK="$HOME/.cache/sketchybar_ripguard.lock"
JQ=/usr/bin/jq

# The public RPC throttles bursts with 429s; back off rather than give up
rpc() {
  local out try
  for try in 1 2 3; do
    out="$(curl -s -m 10 "$RPC" -H 'content-type: application/json' -d "$1")"
    $JQ -e '.result != null' <<<"$out" >/dev/null 2>&1 && { echo "$out"; return 0; }
    sleep $((try * 3))
  done
  return 1
}

sync_ledger() {
  local last before page new="" sig bt failed lamports
  last="$(tail -n1 "$LEDGER" 2>/dev/null | cut -f1)"

  # Newest-first pages of up to 1000, back to the last ledgered signature
  while :; do
    page="$(rpc "$($JQ -nc --arg a "$TREASURY" --arg u "$last" --arg b "${before:-}" \
              '{jsonrpc:"2.0", id:1, method:"getSignaturesForAddress",
                params:[$a, {limit:1000}
                            + (if $u == "" then {} else {until:$u} end)
                            + (if $b == "" then {} else {before:$b} end)]}')" \
            | $JQ -r '.result[] | "\(.signature)\t\(.blockTime)\t\(.err != null)"' 2>/dev/null)" \
      || return 1
    [ -z "$page" ] && break
    new="$page"$'\n'"$new"
    [ "$(wc -l <<<"$page")" -lt 1000 ] && break
    before="$(tail -n1 <<<"$page" | cut -f1)"
  done
  [ -z "$new" ] && return 0

  mkdir -p "${LEDGER%/*}"
  while IFS=$'\t' read -r sig bt failed; do
    [ -z "$sig" ] && continue
    lamports=0
    if [ "$failed" = false ]; then
      sleep 0.5
      lamports="$(rpc "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"getTransaction\",\"params\":[\"$sig\",{\"encoding\":\"jsonParsed\",\"maxSupportedTransactionVersion\":0}]}" \
        | $JQ -er --arg T "$TREASURY" --arg S "$SABLIER" --arg W "$WSOL" '
            .result as $r
            | if ([$r.transaction.message.accountKeys[].pubkey] | index($S)) == null then 0
              else [ $r.meta.postTokenBalances[] | select(.owner == $T and .mint == $W)
                     | . as $p
                     | ($p.uiTokenAmount.amount | tonumber)
                       - ([$r.meta.preTokenBalances[] | select(.accountIndex == $p.accountIndex)
                           | .uiTokenAmount.amount | tonumber] | first // 0) ]
                   | add // 0 | if . > 0 then . else 0 end
              end' 2>/dev/null)" || return 1
    fi
    printf '%s\t%s\t%s\n' "$sig" "$bt" "$lamports" >> "$LEDGER"
  done < <(tail -r <<<"$new")
}

# Several bar items run this at once; one appends, the rest wait for its ledger
find "$LOCK" -maxdepth 0 -mmin +10 -exec rmdir {} \; 2>/dev/null
STATUS=1
for _ in $(seq 120); do
  if mkdir "$LOCK" 2>/dev/null; then
    trap 'rmdir "$LOCK" 2>/dev/null' EXIT
    sync_ledger && STATUS=0
    break
  fi
  sleep 1
done

if [ -s "$LEDGER" ]; then
  $JQ -Rsc 'split("\n") | map(select(length > 0) | split("\t") | select(.[2] != "0")
            | {t: (.[1] | tonumber), lamports: (.[2] | tonumber)})' "$LEDGER"
else
  echo '[]'
fi
exit $STATUS
