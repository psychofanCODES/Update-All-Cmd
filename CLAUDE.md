# CLAUDE.md — Update-All-Cmd

Read [AGENTS.md](AGENTS.md) first for the current diagnostic workflow, consent rules and verification steps. Load [the bundled skill](skills/update-all/SKILL.md) on demand. Use `./install.sh --claude-skill` only when the user requests access across projects. The [engineering handoff](docs/UPDATE_ALL_HANDOFF.md) covers the terminal and package-manager contracts.

Universal, local-first Bash workstation updater for Linux developer machines: one `update-all` command
that auto-discovers distro and dev package managers, streams output without stalls or mid-run prompts,
renders a persistent 2-row amber TUI dock with self-calibrating ETAs, tracks reclaimed disk space, prints
a version receipt, and offers a final menu for reviewing findings, changing settings or finishing.
Personal-workstation tool — **not** fleet/server automation.

## Architecture
- `bin/update-all` — CLI entrypoint, option parser, selftest dispatcher, and main run orchestrator. Sources `lib/*.sh` dynamically (or runs self-contained when `_UA_BUNDLED=1`).
- `lib/colors_and_glyphs.sh` — 256/8/0-color palette, monochrome Unicode glyphs (`↗ ✓ = ✗ · ▲ ◆ → │ ▌`), ASCII fallback, banners, and tool cards.
- `lib/tui.sh` — DECSTBM persistent 2-row TUI progress dock (`--bar=bottom|top|off`), kinetic watcher (`--watcher=hybrid|braille|anthropic`), EWMA ETA store (`timings.tsv`), `SIGWINCH` resize, and min-size compact mode.
- `lib/runner.sh` — zero-stall FIFO watcher loop (`stdbuf -oL -eL`, `timeout -k`), streaming secret redactor, closed-stdin (`</dev/null`) execution, `sudo` keepalive, and non-interactive apt wrapper.
- `lib/discover.sh` — `/etc/os-release` host/distro discovery, safe `PATH` augmentation, bounded version probes, `COVERAGE PREFLIGHT`, and upfront optional choice collection.
- `lib/updaters.sh` — universal Linux updaters (`apt`/`dpkg`, `rpm-ostree`, `dnf5`/`dnf`/`yum`, `pacman`, `zypper`, `apk`, `xbps`, `snap`, `flatpak`, `brew`, `mise`, `volta`, `fnm`, `corepack`, `bun`, `deno`, `npm`, `pnpm`, `yarn`, `claude`, `codex`, `uv`, `pipx`, `rustup`, `cargo`, `gh`, `code`/`codium`/`code-insiders`, `fwupdmgr`) with per-package delta capture.
- `lib/cleanup.sh` — distro-aware system package cleanup + bounded workstation cache cleanup (explicit safe cache dirs, no full-`$HOME` crawl) with reclaimed disk space tracking.
- `lib/safety_coach.sh` — cached & allowlist-aware Homebrew tap trust inspection, OSV.dev `MAL-*`/CVE package audit (CVSS v3.0/v3.1), zero-lockout open-port & VPN/firewall audit (filters Tailscale/VPN, SSH `:22`, mDNS, WS-Discovery, ephemeral UDP, inactive-firewall guard, Samba consolidation, AI endpoint elevation), and guided end-of-run remediation walkthrough with `[a]` allowlist and `[l]` AI safety log export.
- `lib/safety_audit.sh` — local AI & autonomous-agent attack-surface audit (AI key permissions, MCP config hygiene, YOLO autonomy detection, Docker socket exposure, shell-profile secrets, usrmerge-safe `PATH` hijack check), routine security hygiene (reboot-required, `sshd_config`), and redacted `0600` JSON + Markdown AI safety log export (`--safety-only`, `--safety-log`, `--json`).
- `mcp/update_all_mcp.py` & `bin/update-all-mcp` — zero-dependency Python 3 stdio MCP server exposing safe workstation update & Safety Coach tools with dual-gate apply confirmation (`dry_run=false` + `confirm_apply=true`), `fcntl.flock` concurrency lock, 60s apply cooldown, permanent firmware blocking, and `0600` JSONL audit logging.
- `lib/receipt.sh` — version receipt, failed-step details, private last-run report, final menu and agent settings.
- `scripts/build-standalone.sh` — bundles `bin/update-all` + `lib/*.sh` into single-file `dist/update-all`.
- `install.sh` — links both CLI and MCP entrypoints into `~/.local/bin`. Source `scripts/update-all-shell.sh` in interactive Bash for confirmed tab closure.
- `tests/test-output-format.sh` — automated output, redaction, stdin, watcher, Safety Coach, and receipt tests.
- `docs/` — handoff notes + colored SVG previews (`terminal-preview.svg`, `receipt-and-safety-preview.svg`).

## Commands
- Preview with `./bin/update-all --dry-run`. Run live maintenance only with user approval. `--all` includes cleanup and `--non-interactive` skips the final menu.
- Key flags: `--dry-run`, `-a`/`--all`, `--firmware`, `--safety-only`, `--safety-log[=PATH]`, `--json`, `--no-anim`, `--no-color`, `--no-security-scan`, `--non-interactive`, `--watcher=hybrid|braille|anthropic`, `--bar=bottom|top|off`, `-h`/`--help`.
- Build standalone bundle: `./scripts/build-standalone.sh` -> `dist/update-all`.
- Install: `./install.sh` (then ensure `~/.local/bin` is on `PATH`).
- Quality gate (mirror CI before committing):
  - `bash -n bin/update-all lib/*.sh install.sh scripts/build-standalone.sh`
  - `shellcheck bin/update-all lib/*.sh install.sh scripts/build-standalone.sh tests/test-output-format.sh`
  - `bash tests/test-output-format.sh`
  - `python3 tests/test-mcp-server.py`
  - `./bin/update-all --dry-run --no-anim --no-color`
  - `cspell README.md bin/update-all install.sh scripts/build-standalone.sh lib/*.sh docs/UPDATE_ALL_HANDOFF.md cspell.json tests/test-output-format.sh CONTRIBUTING.md SECURITY.md CODE_OF_CONDUCT.md .github/*.md .github/*.yml .github/**/*.md .github/**/*.yml`

## Gotchas
- **Strict Bash 3.2 parse compatibility.** macOS ships Bash 3.2.57 while Linux ships Bash 5.x. Never use `${var,,}`, `declare -A`, `local -n`, `readarray`/`mapfile`, `|&`, or `coproc`; runtime-guard Bash 4+/5+ features (`BASH_VERSINFO[0]`).
- **Public-safe repo.** CI scans for leaked secrets/PII — never commit real `/Users/<name>` or `/home/<name>` paths (only `/home/linuxbrew` is allowlisted), private IPs (`192.168.*`, `100.*`), tokens, keys, or unredacted screenshots.
- **Zero mid-run stalls.** Keep `DEBIAN_FRONTEND=noninteractive`, `NEEDRESTART_MODE=l`, `DPkg::Lock::Timeout=60`, `</dev/null`, and bounded timeouts intact across all command wrappers.
- **Safety invariant.** Missing tools report `SKIP`, never fatal. Firmware (`--firmware`) stays strictly opt-in, cleanup uses explicit bounded targets only, and Safety Coach never auto-deletes packages or alters firewall rules even under `--all`.
