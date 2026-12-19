#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

TARGET=""
CATEGORY=""
PORTS=""
EXTRA=""
SCOPE_FILE=""

CATS=(auth broadcast brute default discovery dos exploit external fuzzer intrusive malware safe version vuln)
INTRUSIVE=(dos exploit intrusive malware)

usage() {
  cat <<EOF
Usage: $(basename "$0") [-t <target>] [-s <scope-file>] [-c <category>] [-p <ports>] [-x <extra args>]

Run nmap's NSE scripts by category with a menu, or directly via -c.

Categories:
  ${CATS[*]}

Options:
  -t <target>   host or IP to scan
  -s <file>     scope file; target must be in scope before scan
  -c <category> category to run (skips the menu)
  -p <ports>    explicit ports, e.g. 22,80,443
  -x <args>     extra nmap arguments (word-split)

Exit codes: 0 ok, 1 usage/runtime error, 2 target out of scope.
EOF
}

while getopts "t:s:c:p:x:h" opt; do
  case "$opt" in
    t) TARGET="$OPTARG" ;;
    s) SCOPE_FILE="$OPTARG" ;;
    c) CATEGORY="$OPTARG" ;;
    p) PORTS="$OPTARG" ;;
    x) EXTRA="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

if [ -z "$TARGET" ]; then
  ask_string TARGET "target host"
fi
[ -n "$TARGET" ] || die "no target given"
TARGET="$(normalize_target "$TARGET")"
[ -n "$TARGET" ] || die "could not normalize target"
is_valid_host "$TARGET"
scope_gate "$TARGET" "$SCOPE_FILE"
require_cmd nmap

NSE_DIR="${NSE_DIR:-/usr/share/nmap/scripts}"
[ -d "$NSE_DIR" ] || die "nmap scripts not found at $NSE_DIR"

cat_count() {
  grep -rlE "categories[^]]*$1" "$NSE_DIR" 2>/dev/null | wc -l
}

if [ -z "$CATEGORY" ]; then
  log_info "available categories:"
  for i in "${!CATS[@]}"; do
    c="${CATS[$i]}"
    n="$(cat_count "$c")"
    [ "$n" -eq 0 ] && continue
    flag=""
    for x in "${INTRUSIVE[@]}"; do
      [ "$x" = "$c" ] && flag=" (intrusive)"
    done
    printf '  %2d) %-12s (%s scripts)%s\n' "$((i+1))" "$c" "$n" "$flag"
  done
  ask_string CHOICE "category number or name"
  [[ "$CHOICE" =~ ^[0-9]+$ ]] && CHOICE="${CATS[$((CHOICE-1))]:-}"
  CATEGORY=""
  for c in "${CATS[@]}"; do
    [ "$c" = "$CHOICE" ] && CATEGORY="$c"
  done
  [ -n "$CATEGORY" ] || die "unknown category: $CHOICE"
fi

for x in "${INTRUSIVE[@]}"; do
  if [ "$x" = "$CATEGORY" ]; then
    log_warn "category '$CATEGORY' contains intrusive scans"
    ask_yes_no "continue anyway?" || { log_warn "aborted"; exit 0; }
  fi
done

count="$(cat_count "$CATEGORY")"
[ "$count" -gt 0 ] || die "category '$CATEGORY' has no scripts on this system"
log_info "category '$CATEGORY': $count scripts available"

log_info "example scripts:"
mapfile -t ex < <(grep -rlE "categories[^]]*$CATEGORY" "$NSE_DIR" 2>/dev/null | sed 's#.*/##; s#\.nse$##' | sort -u | head -5)
if [ "${#ex[@]}" -gt 0 ]; then
  printf '    %s\n' "${ex[@]}"
fi

ensure_out_dir
RUNDIR="$OUT_DIR/$TARGET"
mkdir -p "$RUNDIR"
OUT="$RUNDIR/nse_$CATEGORY.txt"

cmd=(nmap -Pn -oN "$OUT" --script "$CATEGORY")
[ -n "$PORTS" ] && cmd+=(-p "$PORTS")
if [ -n "$EXTRA" ]; then
  # shellcheck disable=SC2206  # intentional word split for user-provided nmap args
  cmd+=($EXTRA)
fi
cmd+=("$TARGET")

log_info "running: ${cmd[*]}"
"${cmd[@]}"
write_manifest "$RUNDIR" "nse" "$TARGET" "ok"
log_ok "output written to $OUT"