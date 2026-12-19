#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

TARGET=""
PROFILE="common"
EVASION="normal"
PORTS=""
AUTHORIZED=""
SCOPE_FILE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") [-t <target>] [-s <scope-file>] [-p <profile>] [-e <evasion>] [-n <ports>] [-y]

nmap wrapper with prebuilt profiles and evasion presets.

Options:
  -t <target>  host or IP to scan
  -s <file>    scope file; target must be in scope before scan
  -p <profile> fast | common | full   (default: common)
                 fast    -F (top 100)
                 common  --top-ports 1000
                 full    -p- (all 65535)
  -e <evasion> normal | stealth | aggressive  (default: normal)
                 stealth    -T2 -f -D RND:10 --data-length 40
                 aggressive -T4
  -n <ports>   explicit ports, e.g. 22,80,443
  -y           confirm you are AUTHORIZED to test the target (required for
               the stealth preset, which uses fragmentation + decoys)

Exit codes: 0 ok, 1 usage/runtime error, 2 target out of scope.
EOF
}

while getopts "t:s:p:e:n:yh" opt; do
  case "$opt" in
    t) TARGET="$OPTARG" ;;
    s) SCOPE_FILE="$OPTARG" ;;
    p) PROFILE="$OPTARG" ;;
    e) EVASION="$OPTARG" ;;
    n) PORTS="$OPTARG" ;;
    y) AUTHORIZED="yes" ;;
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

case "$PROFILE" in
  fast)   SCAN=(-F) ;;
  common) SCAN=(--top-ports 1000) ;;
  full)   SCAN=(-p-) ;;
  *)      die "unknown profile: $PROFILE (fast|common|full)" ;;
esac

case "$EVASION" in
  normal)     EV=() ;;
  stealth)    EV=(-T2 -f -D "RND:10" --data-length 40) ;;
  aggressive) EV=(-T4) ;;
  *)          die "unknown evasion: $EVASION (normal|stealth|aggressive)" ;;
esac

ensure_out_dir
if [ "$EVASION" = "stealth" ] && [ "$AUTHORIZED" != "yes" ]; then
  if [ -t 0 ]; then
    log_warn "stealth preset sends fragmented packets with decoy source addresses"
    ask_yes_no "are you AUTHORIZED to test $TARGET with evasion?" \
      || die "aborted - authorization required for stealth"
    AUTHORIZED="yes"
  else
    die "stealth requires authorization - rerun with -y after confirming your scope"
  fi
fi
RUNDIR="$OUT_DIR/$TARGET"
mkdir -p "$RUNDIR"
XML="$RUNDIR/nmap.xml"
GN="$RUNDIR/nmap.gnmap"
TXT="$RUNDIR/nmap.txt"

log_info "scanning $TARGET [$PROFILE / $EVASION]"
cmd=(nmap -Pn -n --open -oX "$XML" -oN "$TXT" -oG "$GN")
[ -n "$PORTS" ] && cmd+=( -p "$PORTS" )
cmd+=("${SCAN[@]}")
cmd+=("${EV[@]}")
cmd+=("$TARGET")
log_info "running: ${cmd[*]}"
"${cmd[@]}"

mapfile -t open_ports < <(grep -oP '[0-9]+/open' "$GN" 2>/dev/null | cut -d/ -f1 | sort -un)
if [ "${#open_ports[@]}" -gt 0 ]; then
  log_ok "open ports: ${open_ports[*]}"
  grep -oP '[0-9]+/open/tcp//[^/]*' "$GN" 2>/dev/null \
    | sed -E 's#/open/tcp//# #' | awk '!seen[$1]++' | sort -un > "$RUNDIR/ports.txt"
  log_ok "port/service list written to $RUNDIR/ports.txt"
else
  log_warn "no open ports detected"
fi
write_manifest "$RUNDIR" "scan" "$TARGET" "ok"
log_ok "reports written to $RUNDIR"