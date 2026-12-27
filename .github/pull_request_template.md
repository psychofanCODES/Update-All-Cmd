## Summary

- Briefly describe the change and why it is safe.

## Verification

- [ ] Bash syntax and ShellCheck for the affected scripts
- [ ] `./scripts/build-standalone.sh` and bundle verification
- [ ] `bash tests/test-output-format.sh`
- [ ] `python3 tests/test-mcp-server.py`
- [ ] `./bin/update-all --dry-run --no-anim --no-color`
- [ ] `cspell README.md bin/update-all install.sh docs/UPDATE_ALL_HANDOFF.md cspell.json tests/test-output-format.sh CONTRIBUTING.md SECURITY.md CODE_OF_CONDUCT.md .github/*.md .github/*.yml .github/**/*.md .github/**/*.yml`
- [ ] Public-safety scan if docs/output changed

## Safety Notes

- [ ] No secrets, private paths, machine hostnames, or local IPs were added.
- [ ] Cleanup requires an explicit choice or `--all`. Firmware requires separate opt-in.
- [ ] First-party/package-manager commands are preferred over custom update logic.
