#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0")

Runs a non-destructive Linux privilege-escalation checklist.
Markers: [*] info  [+] finding  [!] interesting
EOF
}

if [ "${1:-}" = "-h" ]; then
  usage
  exit 0
fi

section() {
  printf '\n%b[ %s ]%b\n' "$c_bold" "$1" "$c_reset"
}

log_scan_note() {
  log_info "checks are read-only; nothing is modified"
}

log_scan_note

section "system"
printf 'user      : %s\n' "$(id)"
printf 'kernel    : %s\n' "$(uname -a)"
[ -r /etc/os-release ] && sed -n 's/^PRETTY_NAME="\{0,1\}\([^"]*\)"\{0,1\}/distro    : \1/p' /etc/os-release
printf 'uptime    : %s\n' "$(uptime | sed 's/^ *//')"

section "sudo"
if command -v sudo >/dev/null 2>&1; then
  if sudo -n -l >/dev/null 2>&1; then
    if sudo -n -l 2>/dev/null | grep -q NOPASSWD; then
      log_warn "passwordless sudo entries:"
      sudo -n -l 2>/dev/null | sed -n '/NOPASSWD/,/^[^ ]/p' | head -40
    else
      log_info "sudo available but no NOPASSWD rules"
    fi
  else
    log_info "sudo requires a password (non-interactive check skipped)"
  fi
else
  log_info "sudo not installed"
fi

section "suid binaries"
mapfile -t suid < <(find / -xdev -type f -perm /6000 -printf '%p [%u]\n' 2>/dev/null)
if [ "${#suid[@]}" -gt 0 ]; then
  printf '  %s\n' "${suid[@]}"
else
  log_info "no suid binaries found"
fi

section "capabilities"
if command -v getcap >/dev/null 2>&1; then
  caps="$(getcap -r / 2>/dev/null | head -40)" || true
  if [ -n "$caps" ]; then
    printf '%s\n' "$caps"
  else
    log_info "no file capabilities found"
  fi
else
  log_info "getcap not installed"
fi

section "cron"
mapfile -t cronfiles < <(find /etc/cron* /var/spool/cron -type f 2>/dev/null)
if [ "${#cronfiles[@]}" -gt 0 ]; then
  for f in "${cronfiles[@]}"; do
    if [ -w "$f" ]; then
      log_warn "writable cron file: $f"
    else
      printf '  %s\n' "$f"
    fi
  done
else
  log_info "no cron files found"
fi

section "path & writable dirs"
for p in ${PATH//:/ }; do
  [ -d "$p" ] || continue
  if [ -w "$p" ]; then
    log_warn "PATH directory writable by current user: $p"
  fi
done
if [ -w . ]; then
  log_warn "current directory writable: $(pwd)"
fi

section "groups & membership"
id
for g in docker lxd sudo wheel vboxsf; do
  if id -nG 2>/dev/null | tr ' ' '\n' | grep -qx "$g"; then
    log_warn "member of group: $g"
  fi
done

section "other uid-0 accounts"
awk -F: '$3==0 {print "  " $1 " (shell: " $7 ")"}' /etc/passwd

section "world-writable files in /etc"
mapfile -t ww < <(find /etc -xdev -type f -perm /002 -printf '%p\n' 2>/dev/null | head -20)
if [ "${#ww[@]}" -gt 0 ]; then
  printf '  %s\n' "${ww[@]}"
else
  log_info "none found"
fi

section "listening services"
if command -v ss >/dev/null 2>&1; then
  ss -tulpn 2>/dev/null | sed -n '1,40p' || true
else
  log_info "ss not installed"
fi

printf '\n'
log_ok "privesc checklist complete (non-destructive)"