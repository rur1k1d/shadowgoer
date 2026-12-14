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
- **Ethical by default** — recon, enumeration, and defensive-assist only

### Modules

| Command        | Module                 | What it does |
|----------------|------------------------|--------------|
| `recon` `dns`  | `sg_dns_recon.sh`      | Subdomain enumeration: crt.sh certificate transparency + active brute force |
| `scan`         | `sg_portscan.sh`       | nmap wrapper with profiles (`fast` / `common` / `full`) and evasion presets |
| `nse`          | `sg_nse_runner.sh`     | NSE script runner by category, with script counts and intrusive-scan warning |
| `web`          | `sg_web_probe.sh`      | Web fingerprinting: response codes, headers, redirects, page title |
| `privesc`      | `sg_privesc_check.sh`  | Non-destructive Linux privilege-escalation checklist |
| `ir`           | `sg_ir_collect.sh`     | Incident-response evidence collector → timestamped `tar.gz` |
| `osint`        | `sg_osint.sh`          | Passive domain intelligence: DNS records, SPF/DMARC, crt.sh, WHOIS |
| `lookalike`    | `sg_lookalike.sh`      | Typosquat/lookalike domain detection (homoglyphs, wrong TLDs, hooks) |
| `spray`        | `sg_spray.sh`          | Credential-spray wrapper (throttled, authorization-gated) |
| `webscan`      | `sg_webscan.sh`        | Web content/directory enumeration: paths + wordlist + status codes |
| `ssl` `tls`    | `sg_sslcheck.sh`       | TLS health check: cert validity, cipher, legacy-protocol support |
| `dnstools`     | `sg_dnstools.sh`       | DNS records dump + zone-transfer (AXFR) misconfiguration check |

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
./shadowgoer scan -t 10.0.0.5 -p fast -e stealth   # -e stealth now requires -y (you are authorized)
./shadowgoer dns -d example.com
./shadowgoer nse -t 10.0.0.5 -c vuln
./shadowgoer web -u target.example
./shadowgoer privesc
./shadowgoer ir -t engagement-name
./shadowgoer osint -d example.com
./shadowgoer lookalike -d example.com
./shadowgoer spray -t mail.example -s smtp -U users.txt -p Password1 -y
./shadowgoer webscan -t target.example
./shadowgoer ssl -t target.example
./shadowgoer dnstools -d example.com -z
```

`spray` refuses to run without explicit authorization (`-y` or an interactive
yes). Keep threads low (`-c 1`) and add a delay (`-w`) to avoid lockouts.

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
- **v0.4** — report generator: nmap XML / NSE output → clean HTML report
- **v0.5** — `quick-recon` chain: dns → scan → nse in one run
- **v1.0** — orchestrator core with job queue; tools become plugins
- **v2.0** — AI operator: natural-language goal → agent plans and executes the
  recon/scan/report workflow

## Legal notice

Use only against systems you own or are explicitly authorized to test.
This project is a portfolio piece and a learning tool, not a weapon.

## Ethical use disclaimer

- Run only against assets the bug-bounty program lists **in scope**, or
  systems you own / are contractually approved to test.
- Authorization-gated modules: `spray` (credential spraying) and the
  `stealth` port-scan preset (fragmentation + decoy sources) refuse to run
  without explicit consent (`-y` or an interactive yes). Passive, read-only
  checks (`privesc`, `ir`, `osint`, `ssl`) never modify the target.
- No DoS, no flooding, no brute-forcing outside your authority, no
  exfiltration of data you are not authorized to touch.
- Outputs stay in `reports/`; never commit scan data, credentials or
  evidence archives to git.
- This toolkit grants no permission by itself — the program's terms do.

## License

[MIT](LICENSE)