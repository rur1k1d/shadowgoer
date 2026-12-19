#!/usr/bin/env bash
set -euo pipefail

BASH_SOURCE_NAME="${BASH_SOURCE##*/}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/common.sh"

usage() {
  cat <<EOF
sg_webscan — web content / directory enumeration (curl-based)

Usage: $BASH_SOURCE_NAME -t HOST [--scope FILE] [-p PORT] [-s] [-w WORDLISTFILE] [-x EXTS] [-d DELAY] [-o FILE]

Options:
  -t HOST       target hostname or IP (required)
  --scope FILE  scope file; target must be in scope before requests
  -p PORT       port to query (default: 80)
  -s            use https
  -w FILE       wordlist, one path per line (default: small built-in list)
  -x EXTS       extra extensions to probe, comma list (e.g. php,htm,bak)
  -d SECONDS    delay between requests (default: 0)
  -o FILE       save raw results (default: \$OUT_DIR/HOST/webscan_PORT.txt)
  -h            this help

Exit codes:
  0 ok   1 usage/runtime error   2 target out of scope
EOF
}

ARGS="$(getopt -o 't:p:sw:x:d:o:h' -l 'scope:' -- "$@")" || { usage >&2; exit 1; }
eval set -- "$ARGS"

HOST=""
PORT=80
HTTPS=0
WORDLIST=""
EXTS=""
DELAY=0
OUTFILE=""
SCOPE_FILE=""
while true; do
  case "$1" in
    -t) HOST="$2"; shift 2 ;;
    --scope) SCOPE_FILE="$2"; shift 2 ;;
    -p) PORT="$2"; shift 2 ;;
    -s) HTTPS=1; shift ;;
    -w) WORDLIST="$2"; shift 2 ;;
    -x) EXTS="$2"; shift 2 ;;
    -d) DELAY="$2"; shift 2 ;;
    -o) OUTFILE="$2"; shift 2 ;;
    -h) usage; exit 0 ;;
    --) shift; break ;;
    *) usage >&2; exit 1 ;;
  esac
done

[ -n "$HOST" ] || die "target required (see -h)"
HOST="$(normalize_target "$HOST")"
[ -n "$HOST" ] || die "could not normalize target"
is_valid_host "$HOST"
scope_gate "$HOST" "$SCOPE_FILE"
case "$PORT" in
  ''|*[!0-9]*) die "invalid port: $PORT" ;;
esac

DEFAULT_WORDLIST=$(cat <<'W' | sed '/^[[:space:]]*$/d'
/
/robots.txt
/sitemap.xml
/.well-known/security.txt
/wp-login.php
/admin
/admin/
/login
/api
/api/
/v1
/v2
/health
/status
/console
/uploads/
/images/
/js/
/css/
/backup
/db
/config.php
/.env
/.git/config
/server-status
/server-info
/index.html
/index.php
W
)

if [ -n "$WORDLIST" ]; then
  [ -r "$WORDLIST" ] || die "cannot read wordlist: $WORDLIST"
  LIST="$WORDLIST"
else
  LIST=""
fi

PROTO=http
[ "$HTTPS" = 1 ] && PROTO=https
BASE="${PROTO}://${HOST}:${PORT}"
require_cmd curl

ensure_out_dir
OUTFILE="${OUTFILE:-$OUT_DIR/$HOST/webscan_${PORT}.txt}"
mkdir -p "$(dirname "$OUTFILE")"
: > "$OUTFILE" || die "cannot write $OUTFILE"

log_info "probing $BASE with $( [ -n "$LIST" ] && wc -l < "$LIST" || printf '%s' "$(printf '%s\n' "$DEFAULT_WORDLIST" | wc -l)") paths -> $OUTFILE"

probe_path() {
  local p="$1" res code size loc line
  res="$(curl -ksS -o /dev/null -w '%{http_code}|%{size_download}|%{redirect_url}' \
    --max-time 8 --connect-timeout 4 "$BASE$p" 2>/dev/null)" || res="000|0|"
  code="${res%%|*}"; rest="${res#*|}"; size="${rest%%|*}"; loc="${rest#*|}"
  if [ "$code" = "000" ]; then
    return
  fi
  if [ "$code" != "404" ]; then
    line="$code|$size|$loc|$p"
    printf '%s\n' "$line"
    printf '%s\n' "$line" >> "$OUTFILE"
  fi
}

probe_wordlist() {
  while IFS= read -r p || [ -n "$p" ]; do
    [ -z "$p" ] && continue
    probe_path "$p"
    if [ -n "$EXTS" ] && [[ "$p" != *.* ]]; then
      local ext
      for ext in ${EXTS//,/ }; do
        probe_path "$p.$ext"
      done
    fi
    if [ "$DELAY" -gt 0 ] 2>/dev/null; then
      sleep "$DELAY"
    fi
  done
}

format_rows() {
  local line code size loc p
  while IFS= read -r line; do
    printf '%s\n' "$line" | {
      IFS='|' read -r code size loc p
      # shellcheck disable=SC2154  # color vars provided by lib/common.sh
      if [ "$code" -ge 300 ] && [ "$code" -lt 400 ] && [ -n "$loc" ]; then
        printf '%b %-6s %9s  %b%s%b  ->  %s\n' "$c_yellow" "$code" "$size" "$c_bold" "$p" "$c_reset" "$loc"
      elif [ "$code" -ge 200 ] && [ "$code" -lt 300 ]; then
        printf '%b %-6s %9s  %b%s%b\n' "$c_green" "$code" "$size" "$c_bold" "$p" "$c_reset"
      else
        printf '%b %-6s %9s  %s\n' "$c_cyan" "$code" "$size" "$p"
      fi
    }
  done
}

if [ -n "$LIST" ]; then
  probe_wordlist < "$LIST" | format_rows
else
  printf '%s\n' "$DEFAULT_WORDLIST" | probe_wordlist | format_rows
fi
if [ -s "$OUTFILE" ]; then
  log_ok "found $(wc -l < "$OUTFILE" | tr -d ' ') of $( [ -n "$LIST" ] && wc -l < "$LIST" || printf '%s' "$(printf '%s\n' "$DEFAULT_WORDLIST" | wc -l)") paths"
  log_ok "results in $OUTFILE"
else
  log_warn "no interesting paths found"
fi