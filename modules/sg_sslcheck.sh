#!/usr/bin/env bash
set -euo pipefail

BASH_SOURCE_NAME="${BASH_SOURCE##*/}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/common.sh"

usage() {
  cat <<EOF
sg_sslcheck — TLS endpoint health / weakness check (openssl)

Usage: $BASH_SOURCE_NAME -t HOST [-p PORT] [-o FILE]

Options:
  -t HOST     hostname or IP to test (required)
  -p PORT     port (default: 443)
  -o FILE     save summary (default: \$OUT_DIR/HOST/sslcheck_PORT.txt)
  -h          this help

Checks certificate subject/issuer/validity, negotiated TLS version,
cipher, and per-protocol support (SSLv3 / TLS1.0-1.3), warning on
expiring, expired, non-verifiable or legacy-protocol setups.

Exit codes:
  0 ok   1 usage error   3 no TLS service
EOF
}

ARGS="$(getopt -o 't:p:o:h' -- "$@")" || { usage >&2; exit 1; }
eval set -- "$ARGS"

HOST=""
PORT=443
OUTFILE=""
while true; do
  case "$1" in
    -t) HOST="$2"; shift 2 ;;
    -p) PORT="$2"; shift 2 ;;
    -o) OUTFILE="$2"; shift 2 ;;
    -h) usage; exit 0 ;;
    --) shift; break ;;
    *) usage >&2; exit 1 ;;
  esac
done

[ -n "$HOST" ] || die "host required (see -h)"
is_valid_host "$HOST"
case "$PORT" in
  ''|*[!0-9]*) die "invalid port: $PORT" ;;
esac
require_cmd openssl

ensure_out_dir
OUTFILE="${OUTFILE:-$OUT_DIR/$HOST/sslcheck_${PORT}.txt}"
mkdir -p "$(dirname "$OUTFILE")"

log_info "checking TLS on $HOST:$PORT"
set +e
hello="$(printf '\n' | timeout 15 openssl s_client -connect "$HOST:$PORT" -servername "$HOST" 2>&1)"
set -e

if [ -z "$hello" ] || ! printf '%s' "$hello" | grep -qi 'BEGIN CERTIFICATE'; then
  printf '%s\n' "${hello:-no response}" > "$OUTFILE"
  log_err "no TLS service / handshake failed on $HOST:$PORT (see $OUTFILE)"
  exit 3
fi

sanitize() { tr -d '\r'; }

{
  printf 'TLS report for %s:%s\n' "$HOST" "$PORT"
  printf 'generated : %s\n' "$(date -u '+%Y-%m-%d %H:%M UTC')"
  echo

  printf '%s\n' '== negotiated session =='
  printf '%s\n' "$hello" | grep -aE '(New, TLS|Cipher is|Protocol  |Session-ID)'
  echo

  printf '%s\n' '== certificate =='
  printf '%s\n' "$hello" | openssl x509 -noout -subject -issuer -serial -startdate -enddate 2>/dev/null | sanitize
  if printf '%s\n' "$hello" | openssl x509 -checkend 0 >/dev/null 2>&1; then
    printf 'validity  : currently VALID\n'
  else
    printf 'validity  : EXPIRED or not-yet-valid\n'
  fi
  if printf '%s\n' "$hello" | openssl x509 -checkend 2592000 >/dev/null 2>&1; then
    printf 'expiry    : more than 30 days away\n'
  else
    printf 'expiry    : expires within 30 days - RENEW NOW\n'
  fi
  printf '%s\n' "$hello" | openssl x509 -noout -text 2>/dev/null | grep -aE 'Signature Algorithm|Public Key Algorithm|Public-Key|DNS:' | head -8 | sanitize || true
  echo

  printf '%s\n' '== legacy protocol support =='
  for proto in ssl3 tls1 tls1_1 tls1_2 tls1_3; do
    if printf '\n' | timeout 8 openssl s_client -connect "$HOST:$PORT" -servername "$HOST" -"$proto" >/dev/null 2>&1; then
      printf '%-9s supported (WEAK if legacy)\n' "$proto"
    else
      printf '%-9s not supported\n' "$proto"
    fi
  done
} | tee "$OUTFILE"

write_manifest "$(dirname "$OUTFILE")" "sslcheck" "$HOST" "ok"
log_ok "report saved to $OUTFILE"