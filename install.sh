#!/usr/bin/env bash
set -euo pipefail

SHADOWGOER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SHADOWGOER_DIR
source "$SHADOWGOER_DIR/lib/common.sh"

AUTO="no"
CHECK_ONLY="no"
SYNC_BIN="no"

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Checks and installs the tools Shadowgoer needs, and can link the launcher
into your PATH.

Options:
  -y, --yes       install missing tools without asking
  -c, --check     only report what is missing (makes no changes)
  -b, --sync-bin  create a symlink ~/.local/bin/shadowgoer
  -h, --help      show this help

Required tools: curl  dig (dnsutils)  nmap  openssl
Optional tools: whois  hydra  nuclei  httpx  ldapsearch  smbclient
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    -y|--yes)      AUTO="yes" ;;
    -c|--check)    CHECK_ONLY="yes" ;;
    -b|--sync-bin) SYNC_BIN="yes" ;;
    -h|--help)     usage; exit 0 ;;
    *)             die "unknown option: $1" ;;
  esac
  shift
done

BINS=(curl dig nmap openssl)
OPTIONAL_BINS=(whois hydra nuclei httpx ldapsearch smbclient)

pkg_candidates() {
  case "${1}-${PKGMGR}" in
    curl-apt)   echo "curl" ;;
    dig-apt)    echo "dnsutils bind9-dnsutils" ;;
    nmap-apt)   echo "nmap" ;;
    curl-dnf)   echo "curl" ;;
    dig-dnf)    echo "bind-utils" ;;
    nmap-dnf)   echo "nmap" ;;
    curl-pacman) echo "curl" ;;
    dig-pacman)  echo "bind" ;;
    nmap-pacman) echo "nmap" ;;
    openssl-apt)  echo "openssl" ;;
    openssl-dnf)  echo "openssl" ;;
    openssl-pacman) echo "openssl" ;;
    openssl-apk)  echo "openssl" ;;
    curl-apk)   echo "curl" ;;
    dig-apk)    echo "bind-tools" ;;
    nmap-apk)   echo "nmap" ;;
    whois-apt)  echo "whois" ;;
    whois-dnf)  echo "whois" ;;
    whois-pacman) echo "whois" ;;
    whois-apk)  echo "whois" ;;
    hydra-apt)  echo "hydra" ;;
    hydra-dnf)  echo "hydra" ;;
    hydra-pacman) echo "hydra" ;;
    hydra-apk)  echo "hydra" ;;
    nuclei-apt) echo "nuclei" ;;
    nuclei-dnf) echo "nuclei" ;;
    nuclei-pacman) echo "nuclei" ;;
    nuclei-apk) echo "nuclei" ;;
    httpx-apt) echo "httpx" ;;
    httpx-dnf) echo "httpx" ;;
    httpx-pacman) echo "httpx" ;;
    httpx-apk) echo "httpx" ;;
    ldapsearch-apt) echo "ldap-utils" ;;
    ldapsearch-dnf) echo "openldap-clients" ;;
    ldapsearch-pacman) echo "openldap" ;;
    ldapsearch-apk) echo "openldap-clients" ;;
    smbclient-apt) echo "smbclient" ;;
    smbclient-dnf) echo "samba-client" ;;
    smbclient-pacman) echo "smbclient" ;;
    smbclient-apk) echo "samba-client" ;;
    *)          echo "$1" ;;
  esac
}

detect_pkgmgr() {
  if command -v apt-get >/dev/null 2>&1; then
    PKGMGR=apt
  elif command -v dnf >/dev/null 2>&1; then
    PKGMGR=dnf
  elif command -v yum >/dev/null 2>&1; then
    PKGMGR=yum
  elif command -v pacman >/dev/null 2>&1; then
    PKGMGR=pacman
  elif command -v apk >/dev/null 2>&1; then
    PKGMGR=apk
  else
    PKGMGR=""
  fi
}

SUDO=""
root_needed() {
  if [ "$(id -u)" -ne 0 ]; then
    if command -v sudo >/dev/null 2>&1; then
      SUDO="sudo "
      return 0
    fi
    return 1
  fi
  return 0
}

install_one() {
  local bin="$1"
  local pkgs name
  pkgs="$(pkg_candidates "$bin")"
  log_info "installing $bin ($pkgs) via $PKGMGR..."
  case "$PKGMGR" in
    apt)   for name in $pkgs; do
             if $SUDO apt-get install -y -qq "$name" >/dev/null 2>&1; then
               return 0
             fi
           done
           ;;
    dnf|yum)
           if $SUDO dnf install -y "$pkgs" >/dev/null 2>&1 ||
              $SUDO yum install -y "$pkgs" >/dev/null 2>&1; then
             return 0
           fi
           ;;
    pacman)
           if $SUDO pacman -S --noconfirm --needed $pkgs >/dev/null 2>&1; then
             return 0
           fi
           ;;
    apk)   if $SUDO apk add --no-cache $pkgs >/dev/null 2>&1; then
             return 0
           fi
           ;;
  esac
  return 1
}

sync_bin() {
  local dest="$HOME/.local/bin"
  mkdir -p "$dest"
  ln -sfn "$SHADOWGOER_DIR/shadowgoer" "$dest/shadowgoer"
  log_ok "linked $dest/shadowgoer"
  case ":$PATH:" in
    *":$dest:"*) log_ok "already in PATH" ;;
    *) log_warn "$dest is not in PATH — add it or run: $dest/shadowgoer" ;;
  esac
}

detect_pkgmgr
[ "$PKGMGR" ] && log_info "package manager detected: $PKGMGR" || log_info "no package manager detected"

missing=()
for bin in "${BINS[@]}"; do
  if command -v "$bin" >/dev/null 2>&1; then
    log_ok "$bin: present"
  else
    log_warn "$bin: MISSING"
    missing+=("$bin")
  fi
done

missing_opt=()
for bin in "${OPTIONAL_BINS[@]}"; do
  if command -v "$bin" >/dev/null 2>&1; then
    log_ok "$bin: present"
  else
    log_info "$bin: optional (needed only for osint / spray modules)"
    missing_opt+=("$bin")
  fi
done

if [ "$CHECK_ONLY" = "yes" ]; then
  if [ "${#missing[@]}" -eq 0 ]; then
    log_ok "all dependencies satisfied"
    exit 0
  fi
  log_info "install with: ./install.sh --yes"
  exit 1
fi

if [ "${#missing[@]}" -gt 0 ]; then
  if [ -z "$PKGMGR" ]; then
    die "no supported package manager found — install manually: ${missing[*]}"
  fi
  if [ "$AUTO" != "yes" ]; then
    ask_yes_no "install missing tools (${missing[*]})?" || die "aborted by user"
  fi
  if ! root_needed; then
    die "installing packages requires root or sudo"
  fi
  for bin in "${missing[@]}"; do
    if install_one "$bin"; then
      log_ok "$bin installed"
    else
      log_err "failed to install $bin — install it manually"
      exit 1
    fi
  done
else
  log_ok "all dependencies satisfied"
fi

if [ "$SYNC_BIN" = "yes" ]; then
  sync_bin
fi

log_ok "ready — run: $SHADOWGOER_DIR/shadowgoer"