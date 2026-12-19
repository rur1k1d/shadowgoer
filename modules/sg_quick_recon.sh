#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

TARGET=""
PROFILE="common"
EVASION="normal"
AUTHORIZED="no"
SKIP_WEB="no"
SCOPE_FILE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") -t <target> [-s <scope-file>] [-p fast|common|full] [-e normal|stealth|aggressive] [-y] [--skip-web]

One-command recon chain:
  dns/osint -> portscan -> web+ssl -> nse(safe) -> report

Options:
  -t <target>  domain or host
  -s <file>    scope file; target must be in scope before any step runs
  -p <profile> portscan profile (default: common)
  -e <evasion> portscan evasion (default: normal)
  -y           confirm authorization (required for stealth)
  --skip-web   skip web/ssl probes
  -h           show this help

Exit codes: 0 ok, 1 usage/runtime error, 2 target out of scope.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    -t) TARGET="${2:-}"; shift 2 ;;
    -s) SCOPE_FILE="${2:-}"; shift 2 ;;
    -p) PROFILE="${2:-}"; shift 2 ;;
    -e) EVASION="${2:-}"; shift 2 ;;
    -y) AUTHORIZED="yes"; shift ;;
    --skip-web) SKIP_WEB="yes"; shift ;;
    -h) usage; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done

if [ -z "$TARGET" ]; then
  ask_string TARGET "target"
fi
[ -n "$TARGET" ] || die "no target given"
TARGET="$(normalize_target "$TARGET")"
[ -n "$TARGET" ] || die "could not normalize target"
is_valid_host "$TARGET"

scope_gate "$TARGET" "$SCOPE_FILE"

if [ "$EVASION" = "stealth" ]; then
  confirm_authorized "$TARGET" "quick-recon includes stealth scan options" "$AUTHORIZED"
fi

ensure_out_dir
RUNDIR="$OUT_DIR/$TARGET"
mkdir -p "$RUNDIR"
LOG="$RUNDIR/quick-recon.log"
: > "$LOG"

run_step() {
  local name="$1"
  shift
  log_info "[$name] $*"
  printf '\n[%s] %s\n' "$(timestamp_utc)" "$name: $*" >> "$LOG"
  if "$@" >> "$LOG" 2>&1; then
    log_ok "$name complete"
    write_manifest "$RUNDIR" "$name" "$TARGET" "ok"
  else
    log_warn "$name failed (continuing, see $LOG)"
    write_manifest "$RUNDIR" "$name" "$TARGET" "failed"
  fi
}

run_step "dns" bash "$SHADOWGOER_DIR/modules/sg_dns_recon.sh" -d "$TARGET"
run_step "osint" bash "$SHADOWGOER_DIR/modules/sg_osint.sh" -d "$TARGET"
if [ "$AUTHORIZED" = "yes" ]; then
  run_step "scan" bash "$SHADOWGOER_DIR/modules/sg_portscan.sh" -t "$TARGET" -p "$PROFILE" -e "$EVASION" -y
else
  run_step "scan" bash "$SHADOWGOER_DIR/modules/sg_portscan.sh" -t "$TARGET" -p "$PROFILE" -e "$EVASION"
fi
if [ "$SKIP_WEB" != "yes" ]; then
  run_step "web" bash "$SHADOWGOER_DIR/modules/sg_web_probe.sh" -u "$TARGET"
  run_step "ssl" bash "$SHADOWGOER_DIR/modules/sg_sslcheck.sh" -t "$TARGET"
fi
run_step "nse" bash "$SHADOWGOER_DIR/modules/sg_nse_runner.sh" -t "$TARGET" -c safe
run_step "report" bash "$SHADOWGOER_DIR/modules/sg_report.sh" -t "$TARGET"

log_ok "quick recon finished for $TARGET (artifacts: $RUNDIR)"
