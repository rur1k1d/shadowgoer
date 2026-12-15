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

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

is_valid_host() {
  [[ "$1" =~ ^[a-zA-Z0-9._-]+$ ]] || die "invalid target '$1'"
}

ensure_out_dir() {
  mkdir -p "$OUT_DIR" || die "cannot create output dir '$OUT_DIR'"
}

timestamp_utc() {
  date -u '+%Y-%m-%dT%H:%M:%SZ'
}

target_dir() {
  local target="$1"
  printf '%s/%s' "$OUT_DIR" "$target"
}

write_manifest() {
  local dir="$1" module="$2" target="$3" status="${4:-ok}"
  local mf="$dir/manifest.log"
  mkdir -p "$dir"
  printf '%s\t%s\t%s\t%s\n' "$(timestamp_utc)" "$module" "$target" "$status" >> "$mf"
}

confirm_authorized() {
  local target="$1" action="$2" flag="${3:-no}"
  if [ "$flag" = "yes" ]; then
    return 0
  fi
  if [ -t 0 ]; then
    log_warn "$action"
    ask_yes_no "are you AUTHORIZED to test $target?" || die "aborted - authorization required"
    return 0
  fi
  die "authorization required - rerun with -y after confirming your scope"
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