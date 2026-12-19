#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

DOMAIN=""
DC=""
AUTHORIZED="no"
OUTFILE=""
SCOPE_FILE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") -d <domain> [-s <dc-host-or-ip>] [--scope <file>] [-y] [-o <outfile>]

Read-only Active Directory recon (authorized targets only):
  - DNS SRV discovery for domain controllers and Kerberos/KDC/LDAP/GC
  - RootDSE and LDAP naming-context probe (ldapsearch if present)
  - SMB security-mode / signing probe (smbclient if present)
  - Kerberos realm hint (krb5 DNS TXT/_kerberos if present)

Options:
  -d <domain>    AD DNS domain (e.g. corp.example.local)
  -s <server>    domain controller / LDAP server to probe directly
  --scope <file> scope file; domain and DC must be in scope before probes
  -y             confirm you are AUTHORIZED to test this target
  -o <outfile>   output file (default: <out>/<domain>/ad-recon.txt)

Notes:
  - No exploitation, no credential abuse, no password spraying.
  - Requires explicit authorization (-y or interactive confirmation).

Exit codes: 0 ok, 1 usage/runtime error, 2 target out of scope.
EOF
}

ARGS="$(getopt -o 'd:s:yo:h' -l 'scope:' -- "$@")" || { usage >&2; exit 1; }
eval set -- "$ARGS"
while true; do
  case "$1" in
    -d) DOMAIN="$2"; shift 2 ;;
    -s) DC="$2"; shift 2 ;;
    --scope) SCOPE_FILE="$2"; shift 2 ;;
    -y) AUTHORIZED="yes"; shift ;;
    -o) OUTFILE="$2"; shift 2 ;;
    -h) usage; exit 0 ;;
    --) shift; break ;;
    *) usage >&2; exit 1 ;;
  esac
done

if [ -z "$DOMAIN" ]; then
  ask_string DOMAIN "AD domain"
fi
[ -n "$DOMAIN" ] || die "no domain given"
DOMAIN="$(normalize_target "$DOMAIN")"
[ -n "$DOMAIN" ] || die "could not normalize domain"
is_valid_host "$DOMAIN"
if [ -n "$DC" ]; then
  DC="$(normalize_target "$DC")"
  [ -n "$DC" ] || die "could not normalize DC"
  is_valid_host "$DC"
fi
scope_gate "$DOMAIN" "$SCOPE_FILE"
if [ -n "$DC" ]; then
  scope_gate "$DC" "$SCOPE_FILE"
fi

require_cmd dig
confirm_authorized "$DOMAIN" "ad-recon performs AD service discovery and read-only LDAP/SMB probes" "$AUTHORIZED"

ensure_out_dir
RUNDIR="$OUT_DIR/$DOMAIN"
mkdir -p "$RUNDIR"
[ -n "$OUTFILE" ] || OUTFILE="$RUNDIR/ad-recon.txt"

probe_target="$DOMAIN"
[ -n "$DC" ] && probe_target="$DC"

log_info "read-only AD recon for $DOMAIN"
set +e
{
  printf 'SHADOWGOER AD recon (read-only)\n'
  printf 'domain : %s\n' "$DOMAIN"
  printf 'target : %s\n' "$probe_target"
  printf 'time   : %s\n' "$(timestamp_utc)"
  printf '%s\n' '----------------------------------------------'

  printf '%s\n' '[ DNS: domain controllers (SRV) ]'
  dig +short SRV "_ldap._tcp.dc._msdcs.${DOMAIN}" 2>/dev/null || true
  printf '%s\n' '[ DNS: kerberos/kdc/ldap/global catalog (SRV) ]'
  dig +short SRV "_kerberos._tcp.dc._msdcs.${DOMAIN}" 2>/dev/null || true
  dig +short SRV "_kerberos._tcp.${DOMAIN}" 2>/dev/null || true
  dig +short SRV "_kpasswd._tcp.${DOMAIN}" 2>/dev/null || true
  dig +short SRV "_ldap._tcp.${DOMAIN}" 2>/dev/null || true
  dig +short SRV "_gc._tcp.${DOMAIN}" 2>/dev/null || true

  printf '%s\n' '[ DNS: A/AAAA for domain and DC hint ]'
  dig +short A "$DOMAIN" 2>/dev/null || true
  dig +short AAAA "$DOMAIN" 2>/dev/null || true
  if [ -n "$DC" ]; then
    dig +short A "$DC" 2>/dev/null || true
  fi

  printf '%s\n' '[ DNS: kerberos TXT ]'
  dig +short TXT "_kerberos.${DOMAIN}" 2>/dev/null || true

  printf '%s\n' '[ LDAP rootDSE (anonymous/read-only probe) ]'
  if have_cmd ldapsearch; then
    ldapsearch -x -H "ldap://${probe_target}" -s base -b "" \
      defaultNamingContext namingContexts dnsHostName domainFunctionality \
      forestFunctionality domainControllerFunctionality supportedSASLMechanisms 2>&1 | head -60 || true
  else
    printf '%s\n' 'ldapsearch not installed (skipped)'
  fi

  printf '%s\n' '[ SMB security mode probe ]'
  if have_cmd smbclient; then
    smbclient -L "//$probe_target/" -N -m SMB3 2>&1 | head -40 || true
  elif have_cmd smbmap; then
    smbmap -H "$probe_target" -u '' -p '' 2>&1 | head -40 || true
  else
    printf '%s\n' 'smbclient/smbmap not installed (skipped)'
  fi

  printf '%s\n' '[ Kerberos realm hint ]'
  if have_cmd krb5-config; then
    krb5-config --version 2>/dev/null || true
  fi
  printf 'expected realm (heuristic): %s\n' "$(printf '%s' "$DOMAIN" | tr '[:lower:]' '[:upper:]')"

  printf '%s\n' '[ Notes ]'
  printf '%s\n' '- Read-only checks only; no credentials were used.'
  printf '%s\n' '- For deeper AD testing, use an authorized AD-focused workflow/tooling.'
} > "$OUTFILE"
set -e

write_manifest "$RUNDIR" "ad-recon" "$DOMAIN" "ok"
log_ok "AD recon written to $OUTFILE"
cat "$OUTFILE"
