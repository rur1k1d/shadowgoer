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
  -s <file>     scope file; target must be in scope before scan
  -y            confirm you are AUTHORIZED to test this target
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

require_cmd nuclei

if [ -z "$TARGET" ]; then
  ask_string TARGET "target URL or host"
fi
[ -n "$TARGET" ] || die "no target given"
[[ "$TARGET" =~ ^https?:// ]] || TARGET="https://$TARGET"

host="$(printf '%s' "$TARGET" | sed -E 's#^[a-zA-Z]+://##; s#/.*##; s/:.*##')"
is_valid_host "$host"

if [ -n "$SCOPE_FILE" ]; then
  bash "$SHADOWGOER_DIR/modules/sg_scope.sh" -s "$SCOPE_FILE" -c "$host" || die "target is out of scope: $host"
fi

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
