#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

TARGET=""
TEMPLATES=""
AUTHORIZED="no"
SCOPE_FILE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") -t <url-or-host> [-T <nuclei-templates>] [-s <scope-file>] [-y]

Nuclei wrapper (authorized, in-scope only).
Runs nuclei with safe defaults and saves output under reports/<target>/.

Options:
  -t <target>   URL or host (https:// added if missing)
  -T <value>    nuclei -tags/-templates value (passed as: -tags VALUE) 
  -s <file>     scope file; normalized host must be in scope before scan
  -y            confirm you are AUTHORIZED to test this target

Exit codes: 0 ok, 1 usage/runtime error, 2 target out of scope.
EOF
}

while getopts "t:T:s:yh" opt; do
  case "$opt" in
    t) TARGET="$OPTARG" ;;
    T) TEMPLATES="$OPTARG" ;;
    s) SCOPE_FILE="$OPTARG" ;;
    y) AUTHORIZED="yes" ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

if [ -z "$TARGET" ]; then
  ask_string TARGET "target URL or host"
fi
[ -n "$TARGET" ] || die "no target given"
[[ "$TARGET" =~ ^https?:// ]] || TARGET="https://$TARGET"

host="$(normalize_target "$TARGET")"
[ -n "$host" ] || die "could not normalize target"
is_valid_host "$host"
scope_gate "$host" "$SCOPE_FILE"

require_cmd nuclei
confirm_authorized "$host" "nuclei sends active HTTP requests and template checks" "$AUTHORIZED"

ensure_out_dir
RUNDIR="$OUT_DIR/$host"
mkdir -p "$RUNDIR"
OUT="$RUNDIR/nuclei.txt"

cmd=(nuclei -u "$TARGET" -o "$OUT" -stats)
if [ -n "$TEMPLATES" ]; then
  cmd+=(-tags "$TEMPLATES")
fi

log_info "running: ${cmd[*]}"
"${cmd[@]}"
write_manifest "$RUNDIR" "nuclei" "$host" "ok"
log_ok "nuclei output: $OUT"
