#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)}"
source "$SHADOWGOER_DIR/lib/common.sh"

TARGET=""
FORMAT="md"

usage() {
  cat <<EOF
Usage: $(basename "$0") -t <target> [-f md|html]

Generate a report from reports/<target>/ artifacts.
Reads: nmap.txt/.gnmap, nse_*.txt, web probe/ssl/osint/ad-recon outputs, manifest.log.

Options:
  -t <target>  target directory name under reports/
  -f <format>  md (default) or html
EOF
}

while getopts "t:f:h" opt; do
  case "$opt" in
    t) TARGET="$OPTARG" ;;
    f) FORMAT="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

if [ -z "$TARGET" ]; then
  ask_string TARGET "target"
fi
[ -n "$TARGET" ] || die "no target given"
is_valid_host "$TARGET"

RUNDIR="$OUT_DIR/$TARGET"
[ -d "$RUNDIR" ] || die "no report directory found: $RUNDIR"

REPORT_MD="$RUNDIR/report.md"
REPORT_HTML="$RUNDIR/report.html"

{
  printf '# Shadowgoer Report\n\n'
  printf -- "- Target: \`%s\`\n" "$TARGET"
  printf -- '- Generated: %s\n' "$(timestamp_utc)"
  printf -- "- Source: \`%s\`\n\n" "$RUNDIR"

  printf '## Artifacts\n\n'
  find "$RUNDIR" -maxdepth 2 -type f | sort | sed "s#^$RUNDIR/##" | sed 's/^/- /' || true
  printf '\n'

  printf '## Ports / Services\n\n'
  if [ -f "$RUNDIR/nmap.gnmap" ]; then
    grep -oP '[0-9]+/open/tcp//[^/]*' "$RUNDIR/nmap.gnmap" 2>/dev/null | sed -E 's#/open/tcp//# #' | awk '!seen[$1]++' | sed 's/^/- /' || printf -- '- no open ports parsed\n'
  elif [ -f "$RUNDIR/ports.txt" ]; then
    sed 's/^/- /' "$RUNDIR/ports.txt"
  else
    printf -- '- no nmap output found\n'
  fi
  printf '\n'

  printf '## NSE Highlights\n\n'
  if compgen -G "$RUNDIR/nse_*.txt" > /dev/null; then
    for f in "$RUNDIR"/nse_*.txt; do
      printf '### %s\n\n' "$(basename "$f")"
      grep -E '^\||^[0-9]+/tcp|VULNERABLE|open|http-|ssl-|smb-|ftp-' "$f" 2>/dev/null | head -60 | sed 's/^/    /' || true
      printf '\n'
    done
  else
    printf -- '- no NSE output found\n\n'
  fi

  printf '## Web / TLS / OSINT / AD Notes\n\n'
  for f in "$RUNDIR"/web*.txt "$RUNDIR"/sslcheck*.txt "$RUNDIR"/osint.txt "$RUNDIR"/ad-recon.txt; do
    [ -f "$f" ] || continue
    printf '### %s\n\n' "$(basename "$f")"
    sed -n '1,60p' "$f" | sed 's/^/    /'
    printf '\n'
  done

  if [ -f "$RUNDIR/manifest.log" ]; then
    printf '## Run Manifest\n\n'
    printf '| time (UTC) | module | target | status |\n'
    printf '|---|---|---|---|\n'
    awk -F'\t' '{printf "| %s | %s | %s | %s |\n",$1,$2,$3,$4}' "$RUNDIR/manifest.log"
    printf '\n'
  fi
} > "$REPORT_MD"

if [ "$FORMAT" = "html" ]; then
  {
    printf '<!doctype html><html><head><meta charset="utf-8"><title>Shadowgoer Report - %s</title>' "$TARGET"
    printf '<style>body{font-family:ui-monospace,monospace;background:#0b0f14;color:#d7e0ea;padding:24px;max-width:1100px;margin:auto}pre{white-space:pre-wrap;background:#121923;padding:12px;border-radius:8px}h1,h2,h3{color:#ff7a90}a{color:#8ad}code{color:#ffd18a}</style></head><body><pre>'
    sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g' "$REPORT_MD"
    printf '</pre></body></html>'
  } > "$REPORT_HTML"
  log_ok "report written: $REPORT_HTML"
else
  log_ok "report written: $REPORT_MD"
fi
