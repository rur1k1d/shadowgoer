#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

TARGET=""
SERVICE=""
SINGLE_USER=""
USERFILE=""
SINGLE_PASS=""
PASSFILE=""
THREADS=1
DELAY_MS=0
AUTHORIZED="no"
STOP_FIRST="no"
EXTRA=""
OUTFILE=""

DEFAULT_USERS=(root admin administrator user guest test oracle manager support)
DEFAULT_PASSES=(password admin 123456 12345678 welcome123 qwerty Password1! letmein)

usage() {
  cat <<EOF
Usage: $(basename "$0") -t <target> -s <service> [users] [passwords] [-y]

Credential-spray wrapper around hydra, throttled to reduce lockout risk.
AUTHORIZATION REQUIRED: only run against systems you are contracted or
explicitly allowed to test. The module refuses to run without confirmation.

Options:
  -t <target>   host or IP
  -s <service>  hydra service: ssh ftp smtp rdp imap pop3 http-get https-get snmp vnc
  -u <user>     single username (repeat for more, or use -U)
  -U <file>     username list
  -p <pass>     single password (repeat for more, or use -P)
  -P <file>     password list
  -c <int>      hydra concurrency (default 1 — keep low)
  -w <sec>      delay between attempts (default 0; raises the throttle)
  -f            stop after first valid pair found
  -x <args>     extra hydra arguments (word-split)
  -o <outfile>  output file (default: <out>/<target>/spray_<service>.txt)
  -y            confirm authorization non-interactively (CI/scripting)

If no users/passwords are supplied you'll be prompted to use the built-in
starter lists (admin/admin-ish) — only for quick local lab checks.
EOF
}

while getopts "t:s:u:U:p:P:c:w:fx:o:yh" opt; do
  case "$opt" in
    t) TARGET="$OPTARG" ;;
    s) SERVICE="$OPTARG" ;;
    u) SINGLE_USER="$SINGLE_USER $OPTARG" ;;
    U) USERFILE="$OPTARG" ;;
    p) SINGLE_PASS="$SINGLE_PASS $OPTARG" ;;
    P) PASSFILE="$OPTARG" ;;
    c) THREADS="$OPTARG" ;;
    w) DELAY_MS="$((OPTARG * 1000))" ;;
    f) STOP_FIRST="yes" ;;
    x) EXTRA="$OPTARG" ;;
    o) OUTFILE="$OPTARG" ;;
    y) AUTHORIZED="yes" ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

require_cmd hydra

if [ -z "$TARGET" ]; then
  ask_string TARGET "target host"
fi
[ -n "$TARGET" ] || die "no target given"
is_valid_host "$TARGET"

if [ -z "$SERVICE" ]; then
  ask_string SERVICE "service (ssh ftp smtp rdp imap pop3 http-get snmp vnc)"
fi

if [ "$AUTHORIZED" != "yes" ]; then
  if [ -t 0 ]; then
    log_warn "this module runs credential sprays against a specific target"
    ask_yes_no "are you AUTHORIZED to test $TARGET?" || die "aborted — authorization required"
    AUTHORIZED="yes"
  else
    die "authorization required — rerun with -y after confirming your scope"
  fi
fi

if [ -n "$USERFILE" ] && [ -n "$SINGLE_USER" ]; then
  log_warn "both -u and -U given — using the file $USERFILE"
elif [ -z "$USERFILE" ] && [ -z "$SINGLE_USER" ]; then
  ask_yes_no "no usernames given — use built-in starter list?" || die "no usernames supplied"
  SINGLE_USER="${DEFAULT_USERS[*]}"
fi

if [ -n "$PASSFILE" ] && [ -n "$SINGLE_PASS" ]; then
  log_warn "both -p and -P given — using the file $PASSFILE"
elif [ -z "$PASSFILE" ] && [ -z "$SINGLE_PASS" ]; then
  ask_yes_no "no passwords given — use built-in starter list?" || die "no passwords supplied"
  SINGLE_PASS="${DEFAULT_PASSES[*]}"
fi

# build hydra -l/-L (users) and -p/-P (passwords) args; multiple single
# values are materialized into a temp list file because hydra takes one -l/-p
TMPFILES=()
cleanup() {
  [ "${#TMPFILES[@]}" -gt 0 ] && rm -f "${TMPFILES[@]}" 2>/dev/null
}
trap cleanup EXIT

USER_ARG=()
PASS_ARG=()
if [ -n "$USERFILE" ]; then
  [ -r "$USERFILE" ] || die "cannot read user file: $USERFILE"
  USER_ARG=(-L "$USERFILE")
elif [ -n "$SINGLE_USER" ]; then
  read -ra _users <<< "$SINGLE_USER"
  if [ "${#_users[@]}" -eq 1 ]; then
    USER_ARG=(-l "${_users[0]}")
  else
    TMPU="$(mktemp)"
    TMPFILES+=("$TMPU")
    printf '%s\n' "${_users[@]}" > "$TMPU"
    USER_ARG=(-L "$TMPU")
  fi
fi
if [ -n "$PASSFILE" ]; then
  [ -r "$PASSFILE" ] || die "cannot read password file: $PASSFILE"
  PASS_ARG=(-P "$PASSFILE")
elif [ -n "$SINGLE_PASS" ]; then
  read -ra _passes <<< "$SINGLE_PASS"
  if [ "${#_passes[@]}" -eq 1 ]; then
    PASS_ARG=(-p "${_passes[0]}")
  else
    TMPP="$(mktemp)"
    TMPFILES+=("$TMPP")
    printf '%s\n' "${_passes[@]}" > "$TMPP"
    PASS_ARG=(-P "$TMPP")
  fi
fi

ensure_out_dir
RUNDIR="$OUT_DIR/$TARGET"
mkdir -p "$RUNDIR"
[ -n "$OUTFILE" ] || OUTFILE="$RUNDIR/spray_${SERVICE}.txt"

cmd=(hydra)
cmd+=("${USER_ARG[@]}")
cmd+=("${PASS_ARG[@]}")
cmd+=(-t "$THREADS")
[ "$DELAY_MS" -gt 0 ] && cmd+=(-W "$DELAY_MS")
[ "$STOP_FIRST" = "yes" ] && cmd+=(-f)
cmd+=(-o "$OUTFILE")
if [ -n "$EXTRA" ]; then
  # shellcheck disable=SC2206  # intentional word split for user-provided hydra args
  cmd+=($EXTRA)
fi
cmd+=("$SERVICE://$TARGET")

log_info "spraying $TARGET ($SERVICE, $THREADS thread(s))"
log_warn "lockout risk: keep threads/delay sane per target policy"
"${cmd[@]}" || true

if [ -s "$OUTFILE" ] && grep -q 'login:' "$OUTFILE" 2>/dev/null; then
  log_warn "valid credentials found — handle responsibly:"
  grep 'login:' "$OUTFILE" | sed 's/^/    /'
  log_ok "full log written to $OUTFILE"
else
  log_warn "no valid credentials found (see $OUTFILE)"
fi