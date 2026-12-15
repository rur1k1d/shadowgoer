#!/usr/bin/env bash
set -euo pipefail

BASH_SOURCE_NAME="${BASH_SOURCE##*/}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/common.sh"

usage() {
  cat <<EOF
sg_dnstools — DNS record dump + zone-transfer (AXFR) check

Usage: $BASH_SOURCE_NAME -d DOMAIN [-t TYPES] [-r RESOLVER] [-z] [-o FILE]

Options:
  -d DOMAIN    domain to query (required)
  -t TYPES     comma list of record types (default: A,AAAA,NS,MX,TXT,SOA,CAA)
  -r RESOLVER  use this DNS server (e.g. 8.8.8.8)
  -z           attempt a zone transfer against each authoritative NS
  -o FILE      save output (default: \$OUT_DIR/DOMAIN/dnstools.txt)
  -h           this help

Exit codes:
  0 ok   1 usage error
EOF
}

ARGS="$(getopt -o 'd:t:r:zo:h' -- "$@")" || { usage >&2; exit 1; }
eval set -- "$ARGS"

DOMAIN=""
TYPES="A,AAAA,NS,MX,TXT,SOA,CAA"
RESOLVER=""
AXFR=0
OUTFILE=""
while true; do
  case "$1" in
    -d) DOMAIN="$2"; shift 2 ;;
    -t) TYPES="$2"; shift 2 ;;
    -r) RESOLVER="$2"; shift 2 ;;
    -z) AXFR=1; shift ;;
    -o) OUTFILE="$2"; shift 2 ;;
    -h) usage; exit 0 ;;
    --) shift; break ;;
    *) usage >&2; exit 1 ;;
  esac
done

[ -n "$DOMAIN" ] || die "domain required (see -h)"
is_valid_host "$DOMAIN"
require_cmd dig

RT=""
RESOLVER_ARG=""
[ -n "$RESOLVER" ] && RT="@$RESOLVER" && RESOLVER_ARG="@$RESOLVER"

ensure_out_dir
OUTFILE="${OUTFILE:-$OUT_DIR/$DOMAIN/dnstools.txt}"
mkdir -p "$(dirname "$OUTFILE")"
: > "$OUTFILE" || die "cannot write $OUTFILE"

log_info "DNS records for $DOMAIN${RESOLVER:+ via $RESOLVER}"

record_block() {
  local type="$1"
  local args=(+short +time=4 +tries=2)
  printf '%s\n' "[ $type ]"
  [ -n "$RESOLVER" ] && args+=("$RT")
  dig "${args[@]}" "$type" "$DOMAIN" 2>/dev/null | sed '/^$/d' | head -15 || true
  printf '\n'
}

zone_transfer() {
  printf '%s\n' "[ zone-transfer (AXFR) ]"
  local ns nsres hit=0 nrec=0
  mapfile -t ns < <(dig +short +time=4 +tries=2 "${RESOLVER_ARG}" NS "$DOMAIN" 2>/dev/null | sort -u | sed 's/\.$//')
  if [ "${#ns[@]}" -eq 0 ]; then
    printf '%s\n' 'no NS records found - skipping'
    return 0
  fi
  printf 'authoritative NS: %s\n' "${ns[*]}"
  for nameserver in "${ns[@]}"; do
    nsres="$(dig @"${nameserver}" "$DOMAIN" AXFR +time=3 +tries=1 2>/dev/null)" || true
    if printf '%s\n' "$nsres" | grep -qaE 'IN[[:space:]]+(A|MX|NS|TXT|SOA|CNAME)'; then
      nrec="$(printf '%s\n' "$nsres" | grep -acE 'IN[[:space:]]+(A|MX|NS|TXT|SOA|CNAME)')"
      printf 'WARN: %s allows zone transfer (%s records)\n' "$nameserver" "$nrec"
      printf '%s\n' "$nsres" | grep -aE 'IN[[:space:]]+(A|MX|NS|TXT|SOA|CNAME)' | head -20
      hit=1
    else
      printf 'ok:   %s refused transfer\n' "$nameserver"
    fi
  done
  [ "$hit" -eq 1 ] && printf '\n[!] zone transfer is OPEN - DNS misconfiguration\n'
  printf '\n'
}

{
  printf 'DNS report for %s\n' "$DOMAIN"
  printf 'generated : %s\n' "$(date -u '+%Y-%m-%d %H:%M UTC')"
  echo
  for t in ${TYPES//,/ }; do
    record_block "$t"
  done
  [ "$AXFR" = 1 ] && zone_transfer
} | tee "$OUTFILE" | sed 's/^/  /'

write_manifest "$(dirname "$OUTFILE")" "dnstools" "$DOMAIN" "ok"
log_ok "report saved to $OUTFILE"