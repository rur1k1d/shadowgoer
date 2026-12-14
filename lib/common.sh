#!/usr/bin/env bash

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"

# shellcheck disable=SC2034  # color vars are used by sourced modules
if [ -t 1 ]; then
  c_reset=$'\033[0m'
  c_bold=$'\033[1m'
  c_red=$'\033[0;31m'
  c_green=$'\033[0;32m'
  c_yellow=$'\033[0;33m'
  c_magenta=$'\033[0;35m'
  c_cyan=$'\033[0;36m'
else
  c_reset=''; c_bold=''; c_red=''; c_green=''; c_yellow=''; c_magenta=''; c_cyan=''
fi

OUT_DIR="${OUT_DIR:-$SHADOWGOER_DIR/reports}"

log_info()  { printf '%b[*]%b %s\n' "$c_cyan"   "$c_reset" "$*"; }
log_ok()    { printf '%b[+]%b %s\n' "$c_green"  "$c_reset" "$*"; }
log_warn()  { printf '%b[!]%b %s\n' "$c_yellow" "$c_reset" "$*"; }
log_err()   { printf '%b[-]%b %s\n' "$c_red"    "$c_reset" "$*" >&2; }
die()       { log_err "$*"; exit 1; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required tool '$1' is not installed"
}

is_valid_host() {
  [[ "$1" =~ ^[a-zA-Z0-9._-]+$ ]] || die "invalid target '$1'"
}

ensure_out_dir() {
  mkdir -p "$OUT_DIR" || die "cannot create output dir '$OUT_DIR'"
}

ask_string() {
  local __var="$1" __reply
  shift
  printf '%b[?]%b %s: ' "$c_magenta" "$c_reset" "$*"
  read -r __reply || true
  printf -v "$__var" '%s' "$__reply"
}

ask_yes_no() {
  local __reply
  printf '%b[?]%b %s [y/N] ' "$c_magenta" "$c_reset" "$*"
  read -r __reply || true
  case "${__reply,,}" in
    y|yes) return 0 ;;
    *)      return 1 ;;
  esac
}