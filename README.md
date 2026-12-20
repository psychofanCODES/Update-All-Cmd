<div align="center">

# Update All Cmd

**One-stop, local-first Linux workstation updater, plain-English Safety Coach, and zero-dependency MCP server — built for humans and AI agents.**

[![CI](https://github.com/psychofanCODES/Update-All-Cmd/actions/workflows/ci.yml/badge.svg)](https://github.com/psychofanCODES/Update-All-Cmd/actions/workflows/ci.yml)
![Bash CLI](https://img.shields.io/badge/Bash_3.2+-Zero_Stall_TUI-121011?logo=gnubash&logoColor=white)
![Linux](https://img.shields.io/badge/Linux-Universal_Workstations-FCC624?logo=linux&logoColor=111111)
![Safety Coach](https://img.shields.io/badge/Safety_Coach-OSV_+_AI_Surfaces_+_Zero--Lockout-d97706)
![MCP Server](https://img.shields.io/badge/MCP_Server-Zero--Dep_Stdio-0d9488)
![License: MIT](https://img.shields.io/badge/License-MIT-16a34a)

<br/>

![Animated live terminal run of update-all showing streaming updates, anchored bottom dock, changelog receipt, hardened Safety Coach, and AI safety log export](docs/live-run-animated.svg)

</div>

---

## Why This Exists

Modern Linux developer machines juggle OS packages, Homebrew/Linuxbrew, Node/Bun/Deno, Python (`uv`/`pipx`), Rust, coding-agent CLIs, and local AI stacks. And plenty of everyday people try out a local AI tutorial (running a small local model with an agent runtime and a handful of MCP plugins) and end up wondering:

- **Did everything actually update cleanly — without hanging halfway on a `needrestart` prompt or expired `sudo`?**
- **Is my PC still safe, or did a local AI agent or plugin quietly leave a door unlocked on my Wi-Fi?**
- **What even is an "Untrusted Homebrew tap", an unpinned `npx -y` MCP server, or an exposed port — in plain, everyday English?**
- **If I click a fix, will it accidentally lock me out of SSH, break Tailscale VPN, or kill LAN file sharing?**
- **Can I hand one clean, redacted safety log to an AI assistant — or let an AI use an MCP server safely without letting a confused local model break my machine?**

`update-all` answers all five in a single local-first, transparent tool. It is built for personal Linux workstations (Ubuntu/Debian, Fedora/RHEL/Silverblue, Arch, openSUSE, Alpine, Void) — **not** production fleet automation.

```bash
git clone https://github.com/psychofanCODES/Update-All-Cmd.git
cd Update-All-Cmd
./install.sh

update-all --dry-run                 # Preview everything with zero changes
update-all                           # Interactive sweep + live dock + Safety Coach
update-all --all --safety-log        # Unattended safe sweep + 0600 AI safety report
update-all --safety-only             # Fast read-only security & local AI surface audit
```

---

## Architecture: Humans + AI Agents, One Guardrailed Core

![update-all Architecture: Human CLI and AI Agent stdio MCP Server sharing the Hardened Safety Coach Core](docs/architecture-mcp.svg)

---

## Receipt & Hardened Safety Coach

![Upgraded RECEIPT changelog table and hardened Safety Coach walkthrough](docs/receipt-and-safety-preview.svg)

<details>
<summary>View full static live-streaming TUI capture</summary>

![Live streaming TUI and anchored bottom dock preview of update-all](docs/terminal-preview.svg)

</details>

---

## Core Highlights

- **Universal Linux auto-discovery:** Reads `/etc/os-release` and updates every installed distro and developer package manager automatically — missing tools report `SKIP` and never fail the run.
- **Zero-stall, zero-mid-run-Enter execution:** Streams output live via `stdbuf -oL -eL` with closed stdin (`</dev/null`), non-interactive `apt`/`dpkg` flags (`DEBIAN_FRONTEND=noninteractive`, `NEEDRESTART_MODE=l`, `UCF_FORCE_CONFFOLD=1`, `DPkg::Lock::Timeout=60`), background `sudo` keepalive, and bounded timeouts (`timeout -k`) on every tier.
- **Anchored 2-row TUI dock & kinetic watcher:** Pins a live progress dock (`--bar=bottom|top|off`) with self-calibrating EWMA ETAs (`~/.cache/update-all/timings.tsv`), `SIGWINCH` dynamic resize handling, compact terminal fallback, live counters (`↗ ✓ = · ✗`), and monochrome pulsing watcher (`--watcher=hybrid|braille|anthropic`).
- **Dramatic `RECEIPT` changelog table:** Summarizes every upgraded package in a colorized Unicode `WHAT CHANGED` table (`PROGRAM / PACKAGE | BEFORE → AFTER | VIA`), plus reclaimed disk space (`412 MB`), `NEEDS YOUR ATTENTION`, compact `NO ACTION NEEDED`, `RUN DETAILS`, `CLEANUP NEXT STEPS`, and `AFTER-RUN CHECK-IN`.
- **Safe, bounded cleanup:** Distro-aware package cleanup plus explicit bounded workstation cache cleanup (zero full-`$HOME` crawl — never touches project repos, databases, archives, active virtualenvs, or LLM weights).
- **Hardened, Zero-Lockout Safety Coach:** Smart edge-case recognition filters benign Tailscale/VPN, SSH `:22`, mDNS, WS-Discovery, and ephemeral UDP sockets so Safety Coach never spams false positives or recommends commands that break your machine.
- **Local AI & Autonomous Agent Attack-Surface Audit:** Detects well-known local AI exposure vectors (`0.0.0.0` LLM/agent endpoints, unpinned `npx -y`/`uvx` MCP rug-pull vectors, plaintext HTTP MCPs, `curl|sh` MCP commands, global zero-prompt "YOLO" configs, Docker socket root escalation, weak key-file permissions, shell-profile secrets, and usrmerge-safe `PATH` hijacks).
- **One-key AI Safety Log export (`[l]` or `--safety-log`):** Saves a redacted, `chmod 0600` JSON + Markdown handoff packet (`~/.local/state/update-all/safety-logs/latest.json` and `latest.md`) complete with anti-prompt-injection guardrails for any AI assistant.
- **Zero-dependency Stdio MCP Server (`update-all-mcp`):** Pure Python 3 standard-library JSON-RPC 2.0 MCP server with dual-gate apply confirmation, `fcntl.flock` concurrency lock, cooldown loop protection, permanent firmware blocking over MCP, and a `0600` JSONL audit trail.
- **Portable standalone build:** Clean modular `lib/*.sh` tree plus `./scripts/build-standalone.sh` to generate a single-file `dist/update-all` (`0755`).

---

## Hardened Safety Coach (Zero-Lockout Edge-Case Recognition)

Safety Coach runs at the end of `update-all` (or standalone via `update-all --safety-only`; disable with `--no-security-scan`). It **never** auto-deletes packages or alters firewall rules — even under `--all`.

### Smart Noise & Lockout Prevention

Real developer workstations run VPNs, browsers, desktop discovery, SSH, and LAN file shares. Naive port scanners turn those into dozens of scary false positives — and blind `ufw deny` commands can break your setup. Safety Coach explicitly recognizes and protects valid workflows:

| Real-World Edge Case | How Safety Coach Handles It |
| --- | --- |
| **Private VPN / Tailscale (`RFC 6598 CGNAT`, `fd7a:115c:a1e0:*`, `tailscale0`, `wg*`)** | Recognized as private encrypted VPN/tailnet — suppressed from alerts and documented cleanly in the AI safety log. |
| **SSH (`tcp/22`, `sshd`)** | Protected remote access — **never** suggests `sudo ufw deny 22/tcp` lockout; SSH config (`PermitRootLogin`, `PasswordAuthentication`) is audited read-only separately. |
| **LAN File Sharing / Samba (`tcp/445`, `tcp/139`)** | Consolidated into one `WARN · LAN FILE SHARING` entry with read-only inspect default (`ss` / `testparm`) and `[a]` allowlist option — never a blind `ufw deny`. |
| **Ephemeral UDP (`>= 32768`), mDNS (`5353`), WS-Discovery (`3702`), WireGuard (`41641`, `51820`), multicast/link-local** | Filtered cleanly as benign OS/app/VPN networking so browsers, WebRTC, Avahi, and Tailscale are never disrupted. |
| **Inactive firewall (`ufw Status: inactive`)** | Emits **one** consolidated `FIREWALL-INACTIVE` advisory (reminding you to allow SSH/VPN first) instead of repeating useless `sudo ufw deny` commands that become a ticking trap later. |
| **Active Homebrew third-party taps** | If installed tools depend on an `Untrusted` tap, `[1]` defaults to safe `brew tap-info` instead of destructive `brew untap`, with `[a]` to allowlist trusted maintainers. |
| **Linux usrmerge (`/bin -> usr/bin`) & User Private Groups (`775`)** | Dereferences symlinks (`stat -L`) on `$PATH` checks and distinguishes single-user private groups from genuinely shared/world-writable scripts. |
| **Local trust allowlist (`[a]`)** | Saves trusted `tap:<owner>/<repo>`, `port:<proto>:<port>`, or `mcp:<name>` entries to `~/.config/update-all/safety-allowlist.conf` (`0600`). **`MAL-*` and `CRITICAL` findings can never be allowlisted.** |

### Local AI Attack-Surface & Routine Security Checks

| Check | Severity | What It Catches (Plain English) |
| --- | --- | --- |
| **OSV.dev Package Audit** | `CRITICAL` / `HIGH` | OpenSSF `MAL-*` malicious packages and Critical/High CVEs/GHSAs (with full CVSS v3.0/v3.1 scoring) across global `npm`, `uv`, `pipx`, and `cargo`. Sends **only** `(name, ecosystem, version)`. |
| **Exposed Local AI Endpoints** | `HIGH` | Local AI agents, LLM servers, MCP gateways, or vector DBs (`hermes`, `openclaw`, `ollama`, `llama-server`, `vllm`, `open-webui`, `qdrant`, `comfyui`, etc.) bound to `0.0.0.0` / `::` instead of `127.0.0.1` or tailnet VPN (LAN + DNS-rebinding risk). |
| **MCP Supply-Chain Hygiene** | `CRITICAL` / `HIGH` / `WARN` | Inspects local MCP configs (without reading secrets) for `curl\|sh` pipe-execs, plaintext remote `http://` URLs, unpinned floating `npx -y` / `uvx` rug-pull packages, and world/shared-writable local MCP scripts. |
| **AI Autonomy & Host Escalation** | `HIGH` / `WARN` | Global zero-prompt "YOLO" configs (`bypassPermissions`, `approval_policy="never"` + `danger-full-access`), writable `/var/run/docker.sock` (container-to-root escape), world-writable `$PATH` folders, and plaintext API keys inside `.bashrc`/`.zshrc`. |
| **Credential File Permissions** | `HIGH` | Checks `stat` mode (never reads contents!) on `~/.codex/auth.json`, `~/.hermes/.env`, `~/.claude.json`, `~/.ssh/id_*`, `~/.npmrc`, `~/.aws/credentials`, etc., flagging group/world-readable files with `chmod 600`. |
| **Routine Workstation Hygiene** | `HIGH` / `WARN` | Pending kernel/OS security reboots (`/var/run/reboot-required`) and active `sshd` config checks for `PermitRootLogin yes` or `PasswordAuthentication yes`. |

### Full Safety Log Export for AI Agents (`[l]` or `--safety-log`)

Press `[l]` during the Safety Coach walkthrough (or pass `--safety-log` / `--safety-only --safety-log`) to save a redacted, `chmod 0600` handoff bundle:

- `~/.local/state/update-all/safety-logs/latest.json` — Structured JSON (`schema_version: 1`) with actionable findings, blast-radius tags, full suppressed-safe inventory, and explicit `agent_guardrails` (marking third-party advisory summaries as `untrusted_external_data` to prevent indirect prompt injection).
- `~/.local/state/update-all/safety-logs/latest.md` — Plain-English Markdown brief you can hand straight to any AI assistant.

---

## MCP Server (`update-all-mcp`) — Safe AI Agent Integration

`update-all` ships a **zero-dependency Python 3 stdio MCP server** (`bin/update-all-mcp` → `mcp/update_all_mcp.py`, installed automatically by `./install.sh`). It opens **zero network ports** and enforces strict guardrails in code so even a small or overeager local model cannot harm your machine.

### MCP Tools & Resources

| Tool | Mode | Safety Guardrails |
| --- | --- | --- |
| `update_all_status` | Read-only | Discovered package managers, allowlist count, latest safety log summary, and active safety boundaries. |
| `update_all_plan_updates` | Read-only | Dry-run preview (`--dry-run`, optional `live_probes: true`). Zero system changes. |
| `update_all_safety_audit` | Read-only | Runs `--safety-only --json --safety-log`, returning structured findings + exported `latest.json` / `latest.md` paths. |
| `update_all_read_latest_safety_log` | Read-only | Reads the latest exported `json` or `markdown` safety handoff log. |
| `update_all_run_updates` | Guarded | **Defaults to `dry_run: true`.** Applying live updates requires **both** `dry_run: false` **and** `confirm_apply: true`. Permanently blocks `--firmware`, enforces `fcntl.flock` concurrency locking + 60s apply cooldown, runs `--non-interactive`, redacts all output, and logs every call to `mcp-audit.jsonl` (`0600`). |
| `update_all_manage_allowlist` | Guarded | Lists, adds, or removes strict `tap:`, `port:`, or `mcp:` allowlist entries (`confirm: true` required). Hard-refuses `MAL-*`, `CRITICAL`, wildcards, and shell tokens. |

Resources: `update-all://safety-log/latest.json`, `update-all://safety-log/latest.md`, `update-all://allowlist`.

### Registering `update-all-mcp` in Your AI Client

**Antigravity / Claude Code / Cursor (`mcp_config.json` / `.mcp.json`):**

```json
{
  "mcpServers": {
    "update-all": {
      "command": "update-all-mcp",
      "args": []
    }
  }
}
```

**Codex (`~/.codex/config.toml`):**

```toml
[mcp_servers.update_all]
command = "update-all-mcp"
args = []
```

**Hermes (`~/.hermes/config.yaml`):**

```yaml
mcp_servers:
  update-all:
    command: update-all-mcp
    args: []
```

---

## Install & Usage

```bash
# Install both `update-all` and `update-all-mcp` into ~/.local/bin
./install.sh

# Or build a single portable standalone script (dist/update-all)
./scripts/build-standalone.sh
./dist/update-all --dry-run
```

If `~/.local/bin` is not on your `PATH`, add `export PATH="$HOME/.local/bin:$PATH"` to your shell profile.

| Option | What it does |
| --- | --- |
| `--dry-run` | Prints each update command without applying updates. |
| `-a`, `--all` | Auto-approves safe updates and cache cleanup (zero upfront prompts). Firmware stays opt-in (`--firmware`); Safety Coach still walks through findings interactively. |
| `--firmware` | Opts in to applying installable Linux firmware updates (`fwupdmgr`). |
| `--safety-only` | Runs Safety Coach security, local AI attack-surface, and routine hygiene checks only (no package updates). |
| `--safety-log[=PATH]` | Automatically exports redacted JSON + Markdown safety logs at run end. |
| `--json` | With `--safety-only`, prints the structured JSON safety report directly to stdout. |
| `--no-security-scan` | Skips OSV, open-port, local AI surface, and routine Safety Coach scans. |
| `--non-interactive` | Never prompts for keyboard input; prints actionable Safety Coach remedies instead. |
| `--no-anim` | Disables live watcher animations and pinned TUI dock. |
| `--no-color` | Disables ANSI color output (also honors `NO_COLOR`). |
| `--watcher=MODE` | Live watcher style: `hybrid` (default), `braille`, or `anthropic`. |
| `--bar=POS` | Persistent TUI progress dock position: `bottom` (default), `top`, or `off`. |
| `-h`, `--help` | Shows command help. |

---

## Supported Update Surfaces

Missing tools report `SKIP`, never fatal.

| Category | Supported Tools |
| --- | --- |
| **Linux OS Managers** | `dpkg`/`apt`, `rpm-ostree`, `dnf5`/`dnf`/`yum`, `pacman`, `zypper`, `apk`, `xbps` (`xbps-install`) |
| **Desktop & Firmware** | `snap`, `flatpak`, `fwupdmgr` (strictly opt-in via `--firmware` or interactive prompt) |
| **Developer Toolchains** | Homebrew/Linuxbrew (`brew`), `node`/`update-node`, `mise`, `volta`, `fnm`, `corepack`, `pnpm`, `yarn`, `bun`, `deno`, `npm` (self + globals), `uv`, `pipx`, `rustup`, `cargo` (`cargo-install-update`), `gh` extensions, `code`/`codium`/`code-insiders` extensions |
| **Coding-Agent CLIs** | Claude Code (`claude update`), Codex CLI (`codex update`) |
| **Manual by Design** | Project git repos, active agent daemon runtimes (Hermes/OpenClaw), containers/images, conda envs, AUR PKGBUILDs, large LLM weights, shell profile edits |

---

## Configuration

| Environment Variable | Default | Purpose |
| --- | --- | --- |
| `UPDATE_ALL_BAR` | `bottom` | Persistent TUI dock position: `bottom`, `top`, or `off`. |
| `UPDATE_ALL_WATCHER` | `hybrid` | Kinetic watcher style: `hybrid`, `braille`, or `anthropic`. |
| `UPDATE_ALL_ANIM` | `1` | Set to `0` to disable animations and pinned TUI dock. |
| `UPDATE_ALL_COLOR` | `1` | Set to `0` (or set `NO_COLOR`) to disable ANSI colors. |
| `UPDATE_ALL_ASCII` | `0` | Set to `1` to force pure ASCII glyphs instead of Unicode. |
| `UPDATE_ALL_SECURITY_SCAN` | `1` | Set to `0` to skip Safety Coach scans. |
| `UPDATE_ALL_NONINTERACTIVE` | `0` | Set to `1` to disable all keyboard prompts. |
| `UPDATE_ALL_SAFETY_LOG_DIR` | `~/.local/state/update-all/safety-logs` | Directory for exported JSON + Markdown AI safety logs (`0700`/`0600`). |
| `UPDATE_ALL_SAFETY_ALLOWLIST_FILE` | `~/.config/update-all/safety-allowlist.conf` | Local user trust allowlist file (`0600`). |
| `UPDATE_ALL_MCP_COOLDOWN_SEC` | `60` | Minimum seconds between live `update_all_run_updates` MCP applies. |
| `UPDATE_ALL_PROBE_TIMEOUT` | `15s` | Timeout for version and preflight probes. |
| `UPDATE_ALL_STEP_TIMEOUT` | `600s` | Default timeout for package-manager update commands. |
| `UPDATE_ALL_BUILD_TIMEOUT` | `1200s` | Timeout for source-compiling steps (such as `cargo`). |
| `UPDATE_ALL_TIMINGS_FILE` | `~/.cache/update-all/timings.tsv` | Self-calibrating EWMA step-duration store for ETA estimates. |
| `UPDATE_ALL_SUDO_SECRET_KEY` | *(unset)* | Optional external `secret` helper key name for `sudo -S` (piped over stdin, never stored or echoed). |

---

## Safety & Privacy Boundaries

- **Local-first & zero telemetry:** No accounts, no tracking. Package managers talk to their normal registries, and the optional OSV scan sends only `(package, ecosystem, version)` tuples to `api.osv.dev` (disable anytime with `--no-security-scan`).
- **Streaming secret redaction:** Redacts OpenAI keys, GitHub tokens, Slack tokens, AWS access keys, PEM private-key headers, and `TOKEN=`/`PASSWORD=` lines in terminal logs, exported safety logs, and MCP responses.
- **Clean subshell boundary:** Internal compound shell commands unset `BASH_ENV` and `ENV` and invoke `bash --noprofile --norc`.
- **Public-safe repository CI gate:** Automated GitHub Actions checks syntax, ShellCheck, 300+ TDD/PTY/MCP tests, spellcheck, and a strict PII/secret scanner on every commit.

---

## Verification

Run the complete local quality gate (mirrors GitHub Actions CI):

```bash
bash -n bin/update-all bin/update-all-mcp lib/*.sh install.sh scripts/build-standalone.sh
shellcheck bin/update-all bin/update-all-mcp lib/*.sh install.sh scripts/build-standalone.sh tests/test-output-format.sh
bash tests/test-output-format.sh
python3 tests/test-mcp-server.py
./scripts/build-standalone.sh
./bin/update-all --dry-run --no-anim --no-color
./bin/update-all --safety-only --non-interactive --no-anim --no-color
cspell README.md bin/update-all bin/update-all-mcp install.sh scripts/build-standalone.sh lib/*.sh mcp/update_all_mcp.py docs/UPDATE_ALL_HANDOFF.md cspell.json tests/test-output-format.sh tests/test-mcp-server.py CONTRIBUTING.md SECURITY.md CODE_OF_CONDUCT.md .github/*.md .github/*.yml .github/**/*.md .github/**/*.yml
git diff --check
```

---

## Project Layout

```text
.
├── bin/
│   ├── update-all                     # CLI entrypoint & orchestrator
│   └── update-all-mcp                 # Stdio MCP server wrapper
├── lib/
│   ├── colors_and_glyphs.sh           # 256/8/0-color palette, monochrome glyphs, cards
│   ├── tui.sh                         # DECSTBM bottom/top dock, watcher, EWMA ETA store
│   ├── runner.sh                      # Zero-stall FIFO runner, redactor, sudo keepalive
│   ├── discover.sh                    # Universal Linux distro/tool discovery & preflight
│   ├── updaters.sh                    # Distro & dev-tool updaters + delta capture
│   ├── cleanup.sh                     # Distro pkg cleanup + bounded cache cleanup
│   ├── safety_coach.sh                # Smart port/VPN filter, OSV audit, tap trust, walkthrough
│   ├── safety_audit.sh                # Local AI attack surfaces, routine checks, 0600 AI log export
│   └── receipt.sh                     # Upgraded RECEIPT & WHAT CHANGED changelog table
├── mcp/
│   └── update_all_mcp.py              # Zero-dependency Python 3 hardened stdio MCP server
├── scripts/
│   └── build-standalone.sh            # Bundles bin/ + lib/ -> dist/update-all
├── dist/
│   └── update-all                     # Generated standalone single-file build (0755)
├── docs/
│   ├── live-run-animated.svg          # Animated live run, receipt & Safety Coach demo
│   ├── architecture-mcp.svg           # Human CLI + AI MCP + Safety Coach architecture diagram
│   ├── receipt-and-safety-preview.svg # Receipt changelog & hardened Safety Coach preview
│   ├── terminal-preview.svg           # Static full-screen TUI streaming capture
│   └── UPDATE_ALL_HANDOFF.md          # Engineering & UX contract notes
├── tests/
│   ├── test-output-format.sh          # Bash TDD, PTY, redaction, watcher & Safety Coach suite
│   └── test-mcp-server.py             # Automated JSON-RPC 2.0 MCP server & guardrail test suite
├── install.sh                         # Symlinks update-all & update-all-mcp into ~/.local/bin
├── cspell.json
├── LICENSE
└── README.md
```

## License

MIT. See [LICENSE](LICENSE).
