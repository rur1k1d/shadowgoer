#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

SCOPE_FILE=""
TARGET=""
INIT="no"

usage() {
  cat <<EOF
Usage: $(basename "$0") [-s <scope-file>] [-c <target>] [--init <scope-file>]

Scope guard for bug-bounty/engagement targets.
A target is in-scope if it:
  - exactly matches an allowed host/domain/IP line, or
  - is a subdomain of an allowed domain line, or
  - is an IPv4 address inside an allowed IPv4 CIDR (e.g. 10.0.0.0/24).

Targets may be given as host, IP, or URL; scheme/path/port are normalized.
Lines starting with # are ignored.

Options:
  -s <file>     scope file (default: ./scope.txt if present)
  -c <target>   check target against scope (exit 0=in scope, 2=out of scope)
  --init <file> create a scope template
  -h            show this help

Exit codes: 0 in scope, 1 usage/runtime error, 2 out of scope.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    -s) SCOPE_FILE="${2:-}"; shift 2 ;;
    -c) TARGET="${2:-}"; shift 2 ;;
    --init) INIT="yes"; SCOPE_FILE="${2:-}"; shift 2 ;;
    -h) usage; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done

if [ "$INIT" = "yes" ]; then
  [ -n "$SCOPE_FILE" ] || die "scope file path required"
  if [ -e "$SCOPE_FILE" ]; then
    die "refusing to overwrite existing file: $SCOPE_FILE"
  fi
  cat > "$SCOPE_FILE" <<'EOF'
# Shadowgoer scope file
# One allowed target per line: domain, subdomain, IPv4, or IPv4 CIDR.
# Examples:
# example.com
# api.example.com
# 203.0.113.10
# 203.0.113.0/24
EOF
  log_ok "scope template created: $SCOPE_FILE"
  exit 0
fi

[ -n "$SCOPE_FILE" ] || SCOPE_FILE="./scope.txt"
[ -f "$SCOPE_FILE" ] || die "scope file not found: $SCOPE_FILE (use --init)"
[ -n "$TARGET" ] || { ask_string TARGET "target to check"; }
[ -n "$TARGET" ] || die "no target given"
is_valid_scope_target "$TARGET"
TARGET_NORM="$(normalize_target "$TARGET")"
[ -n "$TARGET_NORM" ] || die "could not normalize target '$TARGET'"

hit="no"
while IFS= read -r line || [ -n "$line" ]; do
  line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  [ -z "$line" ] && continue
  case "$line" in \#*) continue ;; esac
  line_norm="$(normalize_scope_entry "$line")"
  [ -n "$line_norm" ] || continue
  if [ "$TARGET_NORM" = "$line_norm" ]; then
    hit="yes"
    printf 'IN SCOPE: %s (matches %s)\n' "$TARGET" "$line"
    break
  fi
  if [[ "$TARGET_NORM" == *".${line_norm}" ]]; then
    hit="yes"
    printf 'IN SCOPE: %s (subdomain of %s)\n' "$TARGET" "$line"
    break
  fi
  if is_ipv4_cidr "$line_norm" && ipv4_in_cidr "$TARGET_NORM" "$line_norm"; then
    hit="yes"
    printf 'IN SCOPE: %s (inside %s)\n' "$TARGET" "$line"
    break
  fi
done < "$SCOPE_FILE"

if [ "$hit" = "yes" ]; then
  exit 0
fi
printf 'OUT OF SCOPE: %s\n' "$TARGET" >&2
exit 2
