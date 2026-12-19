# SHADOWGOER

Modular recon, recon-assist and automation toolkit — written in bash, built to grow.

LinuxChoice-era hacking-tool vibes, rebuilt as a clean, modern, maintainable suite:
twelve standalone tools behind one launcher, ready to become a full automation platform.

Long-term goal (see Roadmap): grow from a script bundle into an orchestrator-based
"AI operator" app — a cyberpunk-style Netrunner that automates the whole
recon → scan → analyze → report loop.

![Shadowgoer demo: launcher and modules](assets/shadowgoer-demo.gif)

*Short demo of the launcher and modules.*

## Features

- **One launcher, many tools** — interactive menu or direct CLI (`shadowgoer <cmd>`)
- **Standalone modules** — every tool works on its own or through the launcher
- **Sane output layout** — all results land in `reports/`, one dir per target
- **Quick recon chain** — `quick` runs dns/osint/scan/web/ssl/nse and builds a report
- **Scope guard** — allowlist check before active testing
- **Ethical by default** — recon, enumeration, and defensive-assist only; active modules are authorization-gated

### Modules

| Command        | Module                 | What it does |
|----------------|------------------------|--------------|
| `quick`        | `sg_quick_recon.sh`    | One-command chain: dns -> osint -> scan -> web/ssl -> nse(safe) -> report |
| `recon` `dns`  | `sg_dns_recon.sh`      | Subdomain enumeration: crt.sh certificate transparency + active brute force |
| `scan`         | `sg_portscan.sh`       | nmap wrapper with profiles (`fast` / `common` / `full`) and evasion presets |
| `nse`          | `sg_nse_runner.sh`     | NSE script runner by category, with script counts and intrusive-scan warning |
| `web`          | `sg_web_probe.sh`      | Web fingerprinting: response codes, headers, redirects, page title |
| `webscan`      | `sg_webscan.sh`        | Web content/directory enumeration: paths + wordlist + status codes |
| `alive`        | `sg_alive.sh`          | Live HTTP(S) probe (httpx when available, curl fallback) |
| `ssl` `tls`    | `sg_sslcheck.sh`       | TLS health check: cert validity, cipher, legacy-protocol support |
| `dnstools`     | `sg_dnstools.sh`       | DNS records dump + zone-transfer (AXFR) misconfiguration check |
| `osint`        | `sg_osint.sh`          | Passive domain intelligence: DNS records, SPF/DMARC, crt.sh, WHOIS |
| `ad` `adrecon` | `sg_ad_recon.sh`       | Read-only AD recon: DC SRV discovery, LDAP rootDSE, SMB probe (auth-gated) |
| `lookalike`    | `sg_lookalike.sh`      | Typosquat/lookalike domain detection (homoglyphs, wrong TLDs, hooks) |
| `nuclei`       | `sg_nuclei.sh`         | Nuclei wrapper (authorized, optional scope-file gate) |
| `spray`        | `sg_spray.sh`          | Credential-spray wrapper (throttled, authorization-gated) |
| `scope`        | `sg_scope.sh`          | Scope allowlist check / template (host, subdomain, IPv4, IPv4 CIDR, URL normalization) |
| `privesc`      | `sg_privesc_check.sh`  | Non-destructive Linux privilege-escalation checklist |
| `ir`           | `sg_ir_collect.sh`     | Incident-response evidence collector -> timestamped `tar.gz` |
| `report`       | `sg_report.sh`         | Build Markdown/HTML report from `reports/<target>/` artifacts |

## Install

```bash
git clone <your-repo-url> Shadowgoer_project
cd Shadowgoer_project
./install.sh            # installs missing tools (curl, dig, nmap, openssl)
./shadowgoer            # interactive menu
```

`./install.sh --check` only reports missing tools without touching the system.

## Usage

Interactive menu (just pick numbers):

```bash
./shadowgoer
```

Direct CLI:

```bash
./shadowgoer quick -t example.com -s ./scope.txt
./shadowgoer scope --init ./scope.txt
./shadowgoer scope -s ./scope.txt -c https://api.example.com/login
./shadowgoer scope -s ./scope.txt -c 10.10.0.55
./shadowgoer scan -t 10.0.0.5 -p fast -e stealth -y
./shadowgoer webscan -t app.example.com --scope ./scope.txt
./shadowgoer ad -d corp.example.local --scope ./scope.txt -y
./shadowgoer alive -l reports/example.com/subdomains.txt -s ./scope.txt
./shadowgoer nuclei -t https://target.example -s ./scope.txt -y
./shadowgoer report -t example.com -f html
./shadowgoer spray -t mail.example -s smtp -U users.txt -p Password1 -y
```

`spray` refuses to run without explicit authorization (`-y` or an interactive
yes). Keep threads low (`-c 1`) and add a delay (`-w`) to avoid lockouts.

Active modules accept `-s <scope-file>` (`--scope <file>` for `webscan` and
`ad`, where `-s` is already used). Targets are normalized before the scope
check: scheme, path, query, port and trailing dot are stripped. Scope entries
support host/domain, IPv4 and IPv4 CIDR.

Exit codes are consistent across active modules: `0` success/in scope, `1`
usage or runtime error, `2` target out of scope.

Each module also has its own `-h` help:

```bash
modules/sg_portscan.sh -h
```

Outputs go under `reports/<target>/` (change with `OUT_DIR=/path ./...`).

## Project layout

```
Shadowgoer_project/
├── shadowgoer            launcher: menu + CLI dispatch
├── install.sh            dependency installer
├── lib/
│   └── common.sh         shared helpers: colors, prompts, output dir
├── modules/              the actual tools (sg_*.sh)
├── reports/              scan output (git-ignored)
└── tests/
    └── run.sh            lint + smoke-test harness
```

## Conventions for new modules

- Each tool lives in `modules/sg_<name>.sh`, is executable and standalone.
- `source "$SHADOWGOER_DIR/lib/common.sh"` and use its helpers.
- Must support `-h`, must not prompt when stdin is not a tty, must write to `$OUT_DIR`.
- Run `bash tests/run.sh` before committing.

See `CONTRIBUTING.md` for the full contract.

## Testing

```bash
bash tests/run.sh
```

Runs `bash -n` syntax checks on every script, best-effort ShellCheck, and
a `-h` smoke test on the launcher and each module.

## Roadmap

- **v0.1** — core toolkit (done)
- **v0.2** — red-team/pentest trio: OSINT, lookalike, credential spray (done)
- **v0.3** — pentest depth: webscan, TLS check, DNS tools (done)
- **v0.4** — quick-recon chain, report generator, scope guard, alive probe, AD recon (read-only), nuclei wrapper (done)
- **v0.5** — JSON output mode, richer parsing, stronger scope/CIDR handling (in progress)
- **v1.0** — orchestrator core with job queue; tools become plugins
- **v2.0** — AI operator: natural-language goal -> agent plans and executes the
  recon/scan/report workflow

## Legal notice

Use only against systems you own or are explicitly authorized to test.
This project is a portfolio piece and a learning tool, not a weapon.

## Ethical use disclaimer

- Run only against assets the bug-bounty program lists **in scope**, or
  systems you own / are contractually approved to test.
- Use `scope` to keep checks inside an explicit allowlist.
- Authorization-gated modules: `ad` (AD recon probes), `nuclei` (active template scan), `spray` (credential spraying), and the
  `stealth` port-scan preset (fragmentation + decoy sources) refuse to run
  without explicit consent (`-y` or an interactive yes). Passive, read-only
  checks (`privesc`, `ir`, `osint`, `ssl`) never modify the target.
- No DoS, no flooding, no brute-forcing outside your authority, no
  exfiltration of data you are not authorized to touch.
- Outputs stay in `reports/`; never commit scan data, credentials or
  evidence archives to git.
- This toolkit grants no permission by itself - the program's terms do.

## License

[MIT](LICENSE)