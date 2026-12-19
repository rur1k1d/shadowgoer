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

normalize_target() {
  local t="$1"
  local lower
  lower="$(printf '%s' "$t" | tr '[:upper:]' '[:lower:]')"
  case "$lower" in
    http://*)  t="${t:7}" ;;
    https://*) t="${t:8}" ;;
  esac
  t="${t%%/*}"
  t="${t%%\?*}"
  t="${t%%\#*}"
  if [[ "$t" == *@* ]]; then
    t="${t#*@}"
  fi
  if [[ "$t" =~ ^\[([0-9A-Fa-f:]+)\](:[0-9]+)?$ ]]; then
    t="${BASH_REMATCH[1]}"
  elif [[ "$t" =~ ^([a-zA-Z0-9._-]+):([0-9]+)$ ]]; then
    t="${BASH_REMATCH[1]}"
  fi
  t="${t%.}"
  printf '%s' "$t" | tr '[:upper:]' '[:lower:]'
}

normalize_scope_entry() {
  local t="$1"
  local lower
  lower="$(printf '%s' "$t" | tr '[:upper:]' '[:lower:]')"
  case "$lower" in
    http://*)  t="${t:7}" ;;
    https://*) t="${t:8}" ;;
  esac
  t="${t%%\?*}"
  t="${t%%\#*}"
  if [[ "$t" == */* ]]; then
    if [[ "$t" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}/[0-9]{1,2}$ ]]; then
      :
    else
      t="${t%%/*}"
    fi
  fi
  if [[ "$t" == *@* ]]; then
    t="${t#*@}"
  fi
  if [[ "$t" =~ ^\[([0-9A-Fa-f:]+)\](:[0-9]+)?$ ]]; then
    t="${BASH_REMATCH[1]}"
  elif [[ "$t" =~ ^([a-zA-Z0-9._-]+):([0-9]+)$ ]]; then
    t="${BASH_REMATCH[1]}"
  fi
  t="${t%.}"
  printf '%s' "$t" | tr '[:upper:]' '[:lower:]'
}

is_ipv4() {
  local ip="$1" o1 o2 o3 o4
  [[ "$ip" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
  o1=${BASH_REMATCH[1]}; o2=${BASH_REMATCH[2]}; o3=${BASH_REMATCH[3]}; o4=${BASH_REMATCH[4]}
  [ "$o1" -le 255 ] && [ "$o2" -le 255 ] && [ "$o3" -le 255 ] && [ "$o4" -le 255 ]
}

ipv4_to_int() {
  local ip="$1" o1 o2 o3 o4
  [[ "$ip" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
  o1=$((10#${BASH_REMATCH[1]})); o2=$((10#${BASH_REMATCH[2]}))
  o3=$((10#${BASH_REMATCH[3]})); o4=$((10#${BASH_REMATCH[4]}))
  printf '%u' "$(( (o1 * 16777216) + (o2 * 65536) + (o3 * 256) + o4 ))"
}

is_ipv4_cidr() {
  local cidr="$1" ip prefix
  [[ "$cidr" =~ ^([0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3})/([0-9]{1,2})$ ]] || return 1
  ip="${BASH_REMATCH[1]}"
  prefix="${BASH_REMATCH[2]}"
  is_ipv4 "$ip" || return 1
  [ "$prefix" -ge 0 ] && [ "$prefix" -le 32 ]
}

ipv4_in_cidr() {
  local ip="$1" cidr="$2" net prefix ip_int net_int mask
  is_ipv4 "$ip" || return 1
  is_ipv4_cidr "$cidr" || return 1
  net="${cidr%/*}"
  prefix="${cidr#*/}"
  ip_int=$(ipv4_to_int "$ip")
  net_int=$(ipv4_to_int "$net")
  if [ "$prefix" -eq 0 ]; then
    mask=0
  else
    mask=$(( (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF ))
  fi
  [ $(( ip_int & mask )) -eq $(( net_int & mask )) ]
}

is_valid_scope_target() {
  local t="$1"
  [ -n "$t" ] || return 1
  [ ${#t} -le 253 ] || return 1
  [[ "$t" =~ ^[a-zA-Z0-9._:/?#@%[:space:]-]+$ ]] || return 1
}

scope_gate() {
  local target="$1" scope_file="$2" norm
  [ -n "$scope_file" ] || return 0
  [ -f "$scope_file" ] || die "scope file not found: $scope_file"
  norm="$(normalize_target "$target")"
  [ -n "$norm" ] || die "could not normalize target '$target'"
  if bash "$SHADOWGOER_DIR/modules/sg_scope.sh" -s "$scope_file" -c "$norm" >/dev/null 2>&1; then
    return 0
  fi
  printf 'OUT OF SCOPE: %s\n' "$target" >&2
  exit 2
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