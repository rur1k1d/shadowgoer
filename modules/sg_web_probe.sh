#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

URL=""
UA="Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-u <url>] [-a <user-agent>]

Fingerprint a web target: response codes, headers, and page title.

Options:
  -u <url>  target URL (host:port is enough; http:// is assumed)
  -a <str>  custom User-Agent string
EOF
}

while getopts "u:a:h" opt; do
  case "$opt" in
    u) URL="$OPTARG" ;;
    a) UA="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

require_cmd curl

if [ -z "$URL" ]; then
  ask_string URL "target url"
fi
[ -n "$URL" ] || die "no target url given"
[[ "$URL" =~ ^https?:// ]] || URL="http://$URL"

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

log_info "requesting headers for $URL"
stream="$(curl -sSIL --max-redirs 5 --max-time 30 -A "$UA" "$URL" 2>/dev/null)" || true
printf '%s\n' "$stream" > "$TMP"
[ -s "$TMP" ] || die "no response from $URL"

codes="$(printf '%s\n' "$stream" | grep -oP 'HTTP/\S+\s+\K[0-9]{3}' | tr '\n' ' ' | sed 's/ $//')" || true
log_info "response codes (per hop): ${codes:-none}"

grab() {
  local key="$1"
  printf '%s\n' "$stream" | grep -i "^${key}:" | tail -n1 | sed -E 's/^[^:]+:[[:space:]]*//; s/\r$//'
}

for hdr in Server X-Powered-By X-Generator Content-Type Set-Cookie; do
  v="$(grab "$hdr")" || true
  [ -n "$v" ] && printf '%b[+]%b %-15s %s\n' "$c_green" "$c_reset" "${hdr}:" "$v"
done

redirs="$(printf '%s\n' "$stream" | grep -i '^location:' | sed -E 's/^[^:]+:[[:space:]]*//')" || true
if [ -n "$redirs" ]; then
  log_info "redirect chain:"
  printf '%s\n' "$redirs" | sed 's/^/    -> /'
fi

log_info "fetching page title"
t="$(curl -fsSL --max-time 30 -A "$UA" "$URL" 2>/dev/null | tr -d '\r\n' | grep -iPo '<title[^>]*>\s*\K.*?(?=</title>)' | head -n1)" || true
if [ -n "$t" ]; then
  printf '%b[+]%b %-15s %s\n' "$c_green" "$c_reset" "Page title :" "$t"
else
  log_info "no <title> tag detected"
fi