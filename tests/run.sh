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

check_scope_gate() {
  local desc="$1"
  local out="$2"
  shift 2
  set +e
  OUT_DIR="$out" bash "$@" >"$out.log" 2>&1
  local rc=$?
  set -e
  if [ "$rc" -eq 2 ] && grep -q "OUT OF SCOPE" "$out.log" && [ ! -d "$out" ]; then
    ok "$desc"
  else
    bad "$desc (rc=$rc)"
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

ok "=== scope guard ==="
tmp_scope="$(mktemp -d)"
cat > "$tmp_scope/scope.txt" <<'EOF'
example.com
10.0.0.0/24
EOF
check "scope exact host" bash modules/sg_scope.sh -s "$tmp_scope/scope.txt" -c example.com
check "scope subdomain" bash modules/sg_scope.sh -s "$tmp_scope/scope.txt" -c api.example.com
check "scope url normalization" bash modules/sg_scope.sh -s "$tmp_scope/scope.txt" -c https://api.example.com:8443/path
check "scope cidr match" bash modules/sg_scope.sh -s "$tmp_scope/scope.txt" -c 10.0.0.55
if bash modules/sg_scope.sh -s "$tmp_scope/scope.txt" -c 10.0.1.55 >/dev/null 2>&1; then
  bad "scope cidr reject"
  FAILS=$((FAILS + 1))
else
  ok "scope cidr reject"
fi
if bash modules/sg_scope.sh -s "$tmp_scope/scope.txt" -c https://evil.test/path >/dev/null 2>&1; then
  bad "scope domain reject"
  FAILS=$((FAILS + 1))
else
  ok "scope domain reject"
fi

ok "=== active module scope gates ==="
check_scope_gate "quick --scope blocks out-of-scope target" "$tmp_scope/out_quick" \
  modules/sg_quick_recon.sh -t https://evil.test/path -s "$tmp_scope/scope.txt" --skip-web
check_scope_gate "portscan -s blocks out-of-scope URL" "$tmp_scope/out_portscan" \
  modules/sg_portscan.sh -t https://evil.test/path -s "$tmp_scope/scope.txt"
check_scope_gate "web -s blocks out-of-scope URL" "$tmp_scope/out_web" \
  modules/sg_web_probe.sh -u https://evil.test/path -s "$tmp_scope/scope.txt"
check_scope_gate "webscan --scope blocks out-of-scope host" "$tmp_scope/out_webscan" \
  modules/sg_webscan.sh -t evil.test --scope "$tmp_scope/scope.txt"
check_scope_gate "alive -s blocks out-of-scope host" "$tmp_scope/out_alive" \
  modules/sg_alive.sh -t evil.test -s "$tmp_scope/scope.txt"
check_scope_gate "nse -s blocks out-of-scope host" "$tmp_scope/out_nse" \
  modules/sg_nse_runner.sh -t evil.test -s "$tmp_scope/scope.txt" -c safe
check_scope_gate "nuclei -s blocks out-of-scope URL" "$tmp_scope/out_nuclei" \
  modules/sg_nuclei.sh -t https://evil.test/path -s "$tmp_scope/scope.txt" -y
check_scope_gate "ad --scope blocks out-of-scope domain" "$tmp_scope/out_ad" \
  modules/sg_ad_recon.sh -d evil.test --scope "$tmp_scope/scope.txt" -y
rm -rf "$tmp_scope"

printf '\n'
if [ "$FAILS" -eq 0 ]; then
  ok "all tests passed"
else
  bad "$FAILS test(s) failed"
  exit 1
fi