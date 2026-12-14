#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-t <tag>]

Collects volatile incident-response evidence from a Linux host
and bundles everything into a timestamped tar.gz archive.

Options:
  -t <tag>  optional tag for the archive name
EOF
}

TAG=""
while getopts "t:h" opt; do
  case "$opt" in
    t) TAG="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

if command -v hostname >/dev/null 2>&1; then
  HNAME="$(hostname)"
else
  HNAME="host"
fi
HNAME="$(printf '%s' "$HNAME" | tr -c 'a-zA-Z0-9' '_')"

STAMP="$(date +%Y%m%d_%H%M%S)"
NAME="evidence_${HNAME}_${STAMP}${TAG:+_${TAG}}"
ensure_out_dir
DIR="$OUT_DIR/$NAME"
mkdir -p "$DIR"

capture() {
  local f="$1"
  shift
  [ $# -eq 0 ] && return
  local bin="$1"
  if command -v "$bin" >/dev/null 2>&1; then
    {
      printf '== %s ==\n' "$*"
      printf '== executed: %s ==\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
      "$@" 2>&1 || true
    } > "$DIR/$f"
  fi
}

log_info "collecting evidence into $DIR"

capture 01_uptime.txt     uptime
capture 02_users.txt      who -u
capture 03_logins.txt     last -n 30
capture 04_processes.txt  ps aux
capture 05_listeners.txt  ss -tulpn
capture 06_connections.txt ss -tanp
capture 07_interfaces.txt ip -brief addr
capture 08_routes.txt     ip route
capture 09_mounts.txt     cat /proc/mounts
capture 10_modules.txt    lsmod
capture 11_dns.txt        cat /etc/resolv.conf
capture 12_hosts.txt      cat /etc/hosts
capture 13_services.txt   systemctl list-units --type=service --state=running
capture 14_kernel.txt     uname -a

if [ -r /var/log/auth.log ]; then
  tail -n 200 /var/log/auth.log > "$DIR/15_auth.log" || true
fi
if [ -r /var/log/syslog ]; then
  tail -n 200 /var/log/syslog > "$DIR/16_syslog.log" || true
fi

find /tmp /var/tmp -xdev -mmin -60 -printf '%TY-%Tm-%Td %TH:%TM %p\n' 2>/dev/null \
  | sort -r > "$DIR/17_recent_tmp.txt" || true

{
  printf 'collected_at: %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  printf 'hostname    : %s\n' "$HNAME"
  printf 'user        : %s\n' "$(id)"
} > "$DIR/MANIFEST.txt"

log_info "packaging archive"
tar -czf "$OUT_DIR/$NAME.tar.gz" -C "$OUT_DIR" "$NAME" 2>/dev/null || die "tar failed"
rm -rf "$DIR"

log_ok "evidence archive: $OUT_DIR/$NAME.tar.gz"
log_ok "entries: $(tar -tzf "$OUT_DIR/$NAME.tar.gz" 2>/dev/null | wc -l | tr -d ' ')"