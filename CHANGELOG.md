# Changelog — SHADOWGOER

All notable changes are documented here. Format based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.4.0] - 2026-12-14

### Added
- Module `sg_quick_recon.sh` - one-command chain (dns/osint/scan/web/ssl/nse/report)
- Module `sg_report.sh` - Markdown/HTML report generator from `reports/<target>/`
- Module `sg_scope.sh` - scope allowlist guard and template initializer
- Module `sg_alive.sh` - live HTTP(S) probing (httpx when available, curl fallback)
- Module `sg_ad_recon.sh` - read-only Active Directory recon (auth-gated)
- Module `sg_nuclei.sh` - nuclei wrapper (auth-gated, optional scope gate)
- `lib/common.sh`: shared helpers (`have_cmd`, `timestamp_utc`, `write_manifest`, `confirm_authorized`)
- `install.sh`: optional dependency checks for nuclei/httpx/ldapsearch/smbclient

### Changed
- Launcher/menu expanded to 18 tools; version bumped to v0.4.
- `sg_web_probe.sh` now writes output + manifest under `reports/<target>/`.
- Core recon modules now append run metadata to `reports/<target>/manifest.log`.

## [0.3.0] - 2026-09-12

### Added
- Module `sg_webscan.sh` — web content/directory enumeration (path + wordlist, status/size/redirects)
- Module `sg_sslcheck.sh` — TLS endpoint health check (cert validity, cipher, legacy protocols)
- Module `sg_dnstools.sh` — DNS records dump + zone-transfer (AXFR) misconfiguration check
- Launcher: `webscan`, `ssl|tls`, `dnstools` commands + menu entries (now 12 tools)
- `install.sh`: `openssl` added to required tools

### Changed
- Startup banner: bold version.

### Fixed
- `sg_spray.sh`: wrong hydra flag (`-U` was service-help, not a user list) — user files now use `-L`, single/logs and multi-`-u`/`-p` values are handled correctly (multi values materialized to a temp list)
- `sg_webscan.sh`: custom wordlist (`-w FILE`) was parsed but never probed — now feeds the probe loop
- `sg_dns_recon.sh`: silent exit when crt.sh data contains no matching subdomain names (`grep` empty under `pipefail`) — guarded
- `sg_sslcheck.sh`: `sanitize()` read `$1` instead of stdin (unbound-variable crash under `set -u`) — now a stdin filter

## [0.2.0] - 2026-09-12

### Added
- Module `sg_osint.sh` — passive domain intelligence (DNS, SPF/DMARC, crt.sh, WHOIS)
- Module `sg_lookalike.sh` — typosquat/lookalike domain detection
- Module `sg_spray.sh` — throttled credential-spray wrapper with authorization gate
- Launcher: `osint`, `lookalike`, `spray` commands + menu entries
- `install.sh`: optional-tools detection for `whois` / `hydra`

### Planned
- Report generator (nmap XML / NSE output → HTML)
- `quick-recon` chain module (dns → scan → nse in one run)
- Orchestrator core with plugin architecture

## [0.1.0] - 2026-09-12

### Added
- Launcher `shadowgoer` with interactive menu and CLI dispatch
- Module `sg_dns_recon.sh` — subdomain enumeration (crt.sh + brute force)
- Module `sg_portscan.sh` — nmap wrapper with profiles and evasion presets
- Module `sg_nse_runner.sh` — NSE script runner by category
- Module `sg_web_probe.sh` — web fingerprinting (codes, headers, title)
- Module `sg_privesc_check.sh` — non-destructive privesc checklist
- Module `sg_ir_collect.sh` — incident-response evidence collector
- Shared helpers in `lib/common.sh`
- Project scaffolding: README, LICENSE, CONTRIBUTING, install.sh, tests

[0.1.0]: https://github.com/<you>/Shadowgoer_project/releases/tag/v0.1.0
[0.2.0]: https://github.com/<you>/Shadowgoer_project/releases/tag/v0.2.0
[0.3.0]: https://github.com/<you>/Shadowgoer_project/releases/tag/v0.3.0