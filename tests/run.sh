#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$SHADOWGOER_DIR"

FAILS=0

ok()  { printf '\033[32m[+] %s\033[0m\n' "$*"; }
bad() { printf '\033[31m[!] %s\033[0m\n' "$*"; }

check() {
  local desc="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    ok "$desc"
  else
    bad "$desc"
    FAILS=$((FAILS + 1))
  fi
}

ok "=== syntax: launcher ==="
check "shadowgoer" bash -n shadowgoer
check "lib/common.sh" bash -n lib/common.sh
for m in modules/*.sh; do
  check "module $(basename "$m")" bash -n "$m"
done

if command -v shellcheck >/dev/null 2>&1; then
  ok "=== shellcheck ==="
  if shellcheck --shell=bash -e SC1090,SC1091 shadowgoer lib/*.sh modules/*.sh >/dev/null 2>&1; then
    ok "shellcheck clean"
  else
    bad "shellcheck reported issues (run it with -f tty to see)"
    FAILS=$((FAILS + 1))
  fi
else
  ok "shellcheck not installed (skipped)"
fi

ok "=== launcher smoke ==="
check "shadowgoer help" bash shadowgoer help

ok "=== module -h smoke ==="
for m in modules/*.sh; do
  check "$(basename "$m") -h" env OUT_DIR="$(mktemp -d)" bash "$m" -h
done

printf '\n'
if [ "$FAILS" -eq 0 ]; then
  ok "all tests passed"
else
  bad "$FAILS test(s) failed"
  exit 1
fi