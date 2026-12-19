#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

INPUT=""
TARGET=""
OUTFILE=""
SCOPE_FILE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") (-l <hosts-file> | -t <host>) [-s <scope-file>] [-o <outfile>]

Probe hosts for live HTTP/HTTPS services (httpx if available, curl fallback).
Options:
  -l <file>  file with hosts/URLs (one per line)
  -t <host>  single host
  -s <file>  scope file; every host must be in scope before probing
  -o <file>  output file (default: <out>/alive/alive.txt or <out>/<host>/alive.txt)

Exit codes: 0 ok, 1 usage/runtime error, 2 target out of scope.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    -l) INPUT="${2:-}"; shift 2 ;;
    -t) TARGET="${2:-}"; shift 2 ;;
    -s) SCOPE_FILE="${2:-}"; shift 2 ;;
    -o) OUTFILE="${2:-}"; shift 2 ;;
    -h) usage; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done

[ -n "$INPUT" ] || [ -n "$TARGET" ] || die "provide -l <file> or -t <host>"
[ -z "$INPUT" ] || [ -r "$INPUT" ] || die "cannot read: $INPUT"

[ -z "$SCOPE_FILE" ] || [ -f "$SCOPE_FILE" ] || die "scope file not found: $SCOPE_FILE"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
if [ -n "$TARGET" ]; then
  TARGET="$(normalize_target "$TARGET")"
  [ -n "$TARGET" ] || die "could not normalize target"
  is_valid_host "$TARGET"
  scope_gate "$TARGET" "$SCOPE_FILE"
  printf '%s\n' "$TARGET" > "$tmp"
else
  while IFS= read -r line || [ -n "$line" ]; do
    line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    [ -z "$line" ] && continue
    case "$line" in \#*) continue ;; esac
    line="$(normalize_target "$line")"
    [ -n "$line" ] || continue
    is_valid_host "$line"
    scope_gate "$line" "$SCOPE_FILE"
    printf '%s\n' "$line" >> "$tmp"
  done < "$INPUT"
fi
INPUT="$tmp"

ensure_out_dir
if [ -n "$TARGET" ]; then
  RUNDIR="$OUT_DIR/$TARGET"
  mkdir -p "$RUNDIR"
  [ -n "$OUTFILE" ] || OUTFILE="$RUNDIR/alive.txt"
else
  RUNDIR="$OUT_DIR/alive"
  mkdir -p "$RUNDIR"
  [ -n "$OUTFILE" ] || OUTFILE="$RUNDIR/alive.txt"
fi

if have_cmd httpx; then
  log_info "probing with httpx"
  httpx -silent -status-code -title -web-server -follow-redirects -l "$INPUT" -o "$OUTFILE"
  write_manifest "$RUNDIR" "alive" "${TARGET:-list}" "ok"
  log_ok "results: $OUTFILE"
  exit 0
fi

require_cmd curl
log_info "probing with curl fallback"
: > "$OUTFILE"
while IFS= read -r host || [ -n "$host" ]; do
  host="$(printf '%s' "$host" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  [ -z "$host" ] && continue
  case "$host" in \#*) continue ;; esac
  for scheme in https http; do
    url="$scheme://$host"
    code="$(curl -ksS -o /dev/null -w '%{http_code}' --max-time 8 "$url" 2>/dev/null || true)"
    if [ -n "$code" ] && [ "$code" != "000" ]; then
      printf '%s\t%s\n' "$code" "$url" | tee -a "$OUTFILE"
      break
    fi
  done
done < "$INPUT"
write_manifest "$RUNDIR" "alive" "${TARGET:-list}" "ok"
log_ok "results: $OUTFILE"
