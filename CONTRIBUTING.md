# Contributing — SHADOWGOER

Thanks for helping this grow. The project started as a revival of old-school
standalone bash hacking tools, but the goal is a maintainable platform.

## Module contract

New tools MUST follow these rules or the test harness will not pass:

1. **Location & naming** — `modules/sg_<name>.sh`, executable, bash shebang.
2. **Standalone** — must work without the launcher:
   `./modules/sg_<name>.sh -h`
3. **Shared lib** — source the helpers:
   ```bash
   SHADOWGOER_DIR="${SHADOWGOER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
   source "$SHADOWGOER_DIR/lib/common.sh"
   ```
4. **`-h` support** — print usage and `exit 0`.
5. **No blocking prompts off a tty** — use `ask_string` / `ask_yes_no`
   (they no-op gracefully in pipelines/CI).
6. **Output location** — write report files under `$OUT_DIR` (default
   `reports/`), one directory per target.
7. **Robustness** — `set -euo pipefail`, guard pipelines that can legally
   return empty (`|| true`), and never modify the scanned host.

## Style

- `bash -n` clean, ShellCheck clean if you have it installed.
- Clear function names over inline magic; keep scripts readable.
- Follow existing patterns — read one module before writing a new one.

## Testing

Always run the harness before pushing:

```bash
bash tests/run.sh
```

## Commits

- Small, focused commits with a single logical change each.
- Reference the module you touched, e.g. `web: handle TLS handshake timeout`.

## Adding a module to the launcher

1. Create `modules/sg_<name>.sh`.
2. Register it in `shadowgoer` (`run_module` + menu case).
3. Add a row to the module table in `README.md`.
4. Add a `CHANGELOG.md` entry.