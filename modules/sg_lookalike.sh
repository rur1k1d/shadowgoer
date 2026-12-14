#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

DOMAIN=""
RESOLVER=""
OUTFILE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") [-d <domain>] [-r <resolver>] [-o <outfile>]

Generates lookalike / typosquat domain candidates for a domain and
checks which ones actually resolve — finds impersonation or squatting.

Candidate types: missing letters, doubled letters, homoglyphs (0/o, 1/l,
4/a ...), wrong TLDs, hyphen typos, and login/verify/admin prefixes.

Options:
  -d <domain>   apex domain to mirror, e.g. example.com
  -r <resolver> DNS resolver to query (default: system resolver)
  -o <outfile>  output file (default: <out>/<domain>/lookalikes.txt)
EOF
}

while getopts "d:r:o:h" opt; do
  case "$opt" in
    d) DOMAIN="$OPTARG" ;;
    r) RESOLVER="$OPTARG" ;;
    o) OUTFILE="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

require_cmd dig

if [ -z "$DOMAIN" ]; then
  ask_string DOMAIN "apex domain to mirror"
fi
[ -n "$DOMAIN" ] || die "no domain given"
is_valid_host "$DOMAIN"
[[ "$DOMAIN" == *.* ]] || die "expected an apex domain like example.com"

BASE="${DOMAIN%.*}"
TLD="${DOMAIN##*.}"
ALT_TLDS=(com net org io co biz info me cc tv xyz top online site store app dev)
HOOKS=(login secure admin account verify my www mail vpn portal)

gen_missing() {
  for ((i = 0; i < ${#BASE}; i++)); do
    printf '%s%s.%s\n' "${BASE:0:i}" "${BASE:i+1}" "$TLD"
  done
}

gen_doubled() {
  for ((i = 0; i < ${#BASE}; i++)); do
    printf '%s%s%s.%s\n' "${BASE:0:i}" "${BASE:i:i+1}" "${BASE:i}" "$TLD"
  done
}

gen_hyphen() {
  for ((i = 1; i < ${#BASE}; i++)); do
    printf '%s-%s.%s\n' "${BASE:0:i}" "${BASE:i}" "$TLD"
  done
}

gen_homoglyph() {
  local c r
  for ((i = 0; i < ${#BASE}; i++)); do
    c="${BASE:i:1}"
    case "$c" in
      o) r="0" ;; 0) r="o" ;;
      l) r="1" ;; 1) r="l" ;;
      a) r="4" ;; 4) r="a" ;;
      e) r="3" ;; 3) r="e" ;;
      s) r="5" ;; 5) r="s" ;;
      i) r="1" ;; *) continue ;;
    esac
    printf '%s%s%s.%s\n' "${BASE:0:i}" "$r" "${BASE:i+1}" "$TLD"
  done
}

gen_wrong_tld() {
  local t
  for t in "${ALT_TLDS[@]}"; do
    [ "$t" = "$TLD" ] && continue
    printf '%s.%s\n' "$BASE" "$t"
  done
}

gen_hooks() {
  local h
  for h in "${HOOKS[@]}"; do
    printf '%s-%s.%s\n' "$h" "$BASE" "$TLD"
    printf '%s%s.%s\n' "$h" "$BASE" "$TLD"
  done
}

ensure_out_dir
RUNDIR="$OUT_DIR/$DOMAIN"
mkdir -p "$RUNDIR"
[ -n "$OUTFILE" ] || OUTFILE="$RUNDIR/lookalikes.txt"

CAND="$(mktemp)"
LIVE="$(mktemp)"
trap 'rm -f "$CAND" "$LIVE"' EXIT

gen_missing >> "$CAND"
gen_doubled >> "$CAND"
gen_hyphen >> "$CAND"
gen_homoglyph >> "$CAND"
gen_wrong_tld >> "$CAND"
gen_hooks >> "$CAND"
sort -u -f -o "$CAND" "$CAND"

log_info "generated $(wc -l < "$CAND" | tr -d ' ') lookalike candidates"

log_info "resolving candidates"
while IFS= read -r fqdn; do
  if [ -n "$RESOLVER" ]; then
    rec="$(dig +short +time=2 +tries=1 "@$RESOLVER" "$fqdn" 2>/dev/null | tr '\n' ' ' | sed 's/ $//')" || true
  else
    rec="$(dig +short +time=2 +tries=1 "$fqdn" 2>/dev/null | tr '\n' ' ' | sed 's/ $//')" || true
  fi
  [ -n "$rec" ] || continue
  printf '%-40s %s\n' "$fqdn" "$rec" >> "$LIVE"
done < "$CAND"

if [ -s "$LIVE" ]; then
  sort -u -f "$LIVE" > "$OUTFILE"
  n="$(wc -l < "$OUTFILE" | tr -d ' ')"
  log_warn "$n lookalike domain(s) resolving — review:"
  cat "$OUTFILE"
  log_ok "results written to $OUTFILE"
else
  log_ok "no lookalike candidates resolve (clean — for now)"
  : > "$OUTFILE"
fi