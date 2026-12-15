#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

DOMAIN=""
OUTFILE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") [-d <domain>] [-o <outfile>]

Passive OSINT snapshot of a domain: DNS records, SPF/DMARC,
certificate transparency, and WHOIS (registrar + owning org netblock).

Collects public data only; no active scanning of the target.

Options:
  -d <domain>   target domain (apex, e.g. example.com)
  -o <outfile>  output file (default: <out>/<domain>/osint.txt)
EOF
}

while getopts "d:o:h" opt; do
  case "$opt" in
    d) DOMAIN="$OPTARG" ;;
    o) OUTFILE="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

require_cmd curl
require_cmd dig

if [ -z "$DOMAIN" ]; then
  ask_string DOMAIN "target domain"
fi
[ -n "$DOMAIN" ] || die "no target domain given"
is_valid_host "$DOMAIN"

ensure_out_dir
RUNDIR="$OUT_DIR/$DOMAIN"
mkdir -p "$RUNDIR"
[ -n "$OUTFILE" ] || OUTFILE="$RUNDIR/osint.txt"

IP="$(dig +short A "$DOMAIN" 2>/dev/null | head -n1)" || true

log_info "collecting passive intel for $DOMAIN"
set +e
{
  printf 'SHADOWGOER OSINT snapshot\n'
  printf 'domain : %s\n' "$DOMAIN"
  printf 'time   : %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  printf '%s\n' '----------------------------------------------'

  printf '%s\n' '[ A / AAAA ]'
  dig +short A "$DOMAIN"
  dig +short AAAA "$DOMAIN"

  printf '%s\n' '[ NS ]'
  dig +short NS "$DOMAIN"

  printf '%s\n' '[ MX ]'
  dig +short MX "$DOMAIN"

  printf '%s\n' '[ TXT ]'
  dig +short TXT "$DOMAIN"

  printf '%s\n' '[ SPF / DMARC ]'
  dig +short TXT "$DOMAIN" | grep -i 'spf1'
  dig +short TXT "_dmarc.$DOMAIN"

  printf '%s\n' '[ certificate transparency (crt.sh) ]'
  crt="$(curl -fsS --connect-timeout 5 --max-time 10 "https://crt.sh/?q=%.${DOMAIN}&output=json" 2>/dev/null)"
  if [ -n "$crt" ]; then
    printf 'certs issued: %s\n' "$(printf '%s' "$crt" | grep -oE '"not_before"' | wc -l | tr -d ' ')"
    printf 'latest expiry: %s\n' "$(printf '%s' "$crt" | grep -oE '"not_after"[^,]*' | sort | tail -n1 | sed 's/"not_after": *"//; s/"//')"
    printf 'issuers seen : %s\n' "$(printf '%s' "$crt" | grep -oE '"issuer_name"[^,]*' | sed 's/"issuer_name": *"//; s/"//' | sort -u | tr '\n' ' ')"
  else
    printf '%s\n' 'crt.sh unreachable (network-blocked)'
  fi

  printf '%s\n' '[ WHOIS domain ]'
  if command -v whois >/dev/null 2>&1; then
    if command -v timeout >/dev/null 2>&1; then
      timeout 15 whois "$DOMAIN" 2>/dev/null | grep -iE '^\s*(creation|created|registry expiry|expiry|registrar:|name server|nserver|status:|paid-till|updated date)' | head -20
    else
      whois "$DOMAIN" 2>/dev/null | grep -iE '^\s*(creation|created|registry expiry|expiry|registrar:|name server|nserver|status:|paid-till|updated date)' | head -20
    fi
  else
    printf '%s\n' 'whois not installed (install it for WHOIS data)'
  fi

  printf '%s\n' '[ WHOIS owning IP block ]'
  if command -v whois >/dev/null 2>&1 && [ -n "$IP" ]; then
    if command -v timeout >/dev/null 2>&1; then
      timeout 15 whois "$IP" 2>/dev/null | grep -iE '^(netrange|cidr|orgname|netname|netname:|org:|country|owner|route:|origin:)' | head -20
    else
      whois "$IP" 2>/dev/null | grep -iE '^(netrange|cidr|orgname|netname|netname:|org:|country|owner|route:|origin:)' | head -20
    fi
  else
    printf '%s\n' "no A record resolved (or whois not installed)"
  fi
} > "$OUTFILE"
set -e

if [ -s "$OUTFILE" ]; then
  write_manifest "$RUNDIR" "osint" "$DOMAIN" "ok"
  log_ok "snapshot written to $OUTFILE"
  cat "$OUTFILE"
else
  die "no data collected"
fi