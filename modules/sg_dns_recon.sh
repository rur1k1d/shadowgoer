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

Subdomain enumeration:
  1. passive  - certificate transparency logs (crt.sh)
  2. active   - brute force over common hostnames

Options:
  -d <domain>    target domain
  -r <resolver>  DNS resolver to query (default: system resolver)
  -o <outfile>   output file (default: <out>/<domain>/subdomains.txt)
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
[ -n "$OUTFILE" ] || OUTFILE="$RUNDIR/subdomains.txt"

DOMAIN_PAT="$(printf '%s' "$DOMAIN" | sed 's/\./\\\\./g')"
TMPJ="$(mktemp)"
TMPC="$(mktemp)"
TMPLIVE="$(mktemp)"
trap 'rm -f "$TMPJ" "$TMPC" "$TMPLIVE"' EXIT

log_info "passive phase: certificate transparency (crt.sh)"
if curl -fsS --max-time 30 "https://crt.sh/?q=*.${DOMAIN}&output=json" -o "$TMPJ" 2>/dev/null && [ -s "$TMPJ" ]; then
  grep -oE "[a-zA-Z0-9_*-]+\.${DOMAIN_PAT}" "$TMPJ" \
    | sed 's/^\**//; s/\.$//' \
    | sort -u -f > "$TMPC" || true
  log_ok "passive candidates: $(wc -l < "$TMPC" | tr -d ' ')"
else
  log_warn "crt.sh unreachable; continuing with active phase only"
fi

log_info "active phase: brute force over common hostnames"
for sub in www mail ftp admin api dev test staging vpn vpn2 remote portal web app ns1 ns2 smtp pop3 imap dns gateway proxy cms blog shop cdn git gitlab github status support help docs auth sso login wireguard openvpn k8s kubernetes grafana prometheus jenkins ci cd monitoring backup db mysql pgsql redis elastic kibana log logs storage files fileserver mx1 mx2 intranet extranet _autodiscover; do
  if grep -qi "^${sub}.${DOMAIN}$" "$TMPC" 2>/dev/null; then
    continue
  fi
  printf '%s\n' "${sub}.${DOMAIN}" >> "$TMPC"
done
sort -u -f -o "$TMPC" "$TMPC"

log_info "resolving candidates with dig"
while IFS= read -r fqdn; do
  if [ -n "$RESOLVER" ]; then
    rec="$(dig +short +time=2 +tries=1 "@$RESOLVER" "$fqdn" 2>/dev/null | tr '\n' ' ' | sed 's/ $//')" || true
  else
    rec="$(dig +short +time=2 +tries=1 "$fqdn" 2>/dev/null | tr '\n' ' ' | sed 's/ $//')" || true
  fi
  [ -n "$rec" ] || continue
  printf '%-40s %s\n' "$fqdn" "$rec" >> "$TMPLIVE"
done < "$TMPC"

if [ -s "$TMPLIVE" ]; then
  awk '!seen[$1]++' "$TMPLIVE" | sort -u -f > "$OUTFILE"
  write_manifest "$RUNDIR" "dns-recon" "$DOMAIN" "ok"
  log_ok "$(wc -l < "$OUTFILE" | tr -d ' ') live subdomains written to $OUTFILE"
  printf '\n%bLive subdomains%b\n' "$c_bold" "$c_reset"
  cat "$OUTFILE"
else
  log_warn "no resolvable subdomains found"
  : > "$OUTFILE"
  write_manifest "$RUNDIR" "dns-recon" "$DOMAIN" "empty"
  exit 0
fi