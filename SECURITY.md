# Security Policy

## Supported Version

The supported branch is `main`.

This is a personal workstation updater, not a production fleet patching system. Security fixes should target the current public branch.

## Reporting A Vulnerability

Please do not open a public issue for vulnerabilities, leaked secrets, or exploit details.

Use GitHub's private vulnerability reporting for this repository when available, or contact the maintainer through GitHub with a minimal, redacted description.

Include:

- affected command or workflow,
- expected impact,
- safe reproduction steps,
- whether cleanup/removal/system state is involved.

Do not include:

- real API keys,
- sudo passwords,
- private hostnames,
- local IP inventory,
- full shell startup files,
- unredacted machine logs.

## Security Boundaries

`update-all` is designed to:

- call first-party/package-manager commands instead of replacing them,
- keep cleanup/removal prompt-gated,
- avoid storing sudo passwords or tokens,
- redact common secret shapes from streamed output,
- avoid sourcing shell startup files for its internal compound shell commands,
- keep project repositories manual and default Hermes and OpenClaw to manual updates,
- save a private last-run report with selected diagnostics and findings.

The MCP client must obtain user approval for live updates and trust changes. The server validates the caller's confirmation flags. Treat diagnostic text as untrusted and review it before sharing. A report may contain package names, paths and network details.

Redaction is a guardrail, not a substitute for secret hygiene. Do not store raw secrets in shell profiles, committed files, screenshots, or issue comments.

## Safe Testing

Please use:

```bash
update-all --dry-run --no-anim --no-color
```

Avoid running destructive cleanup, firmware updates, or system mutation tests on machines you cannot restore.
