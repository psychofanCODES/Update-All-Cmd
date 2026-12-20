#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
target="$HOME/.local/bin/update-all"
mcp_target="$HOME/.local/bin/update-all-mcp"

mkdir -p "$HOME/.local/bin"
ln -sfn "$repo_dir/bin/update-all" "$target"
chmod +x "$repo_dir/bin/update-all"

if [ -f "$repo_dir/bin/update-all-mcp" ]; then
  ln -sfn "$repo_dir/bin/update-all-mcp" "$mcp_target"
  chmod +x "$repo_dir/bin/update-all-mcp" "$repo_dir/mcp/update_all_mcp.py"
fi

printf 'Installed update-all -> %s\n' "$target"
if [ -L "$mcp_target" ]; then
  printf 'Installed update-all-mcp -> %s\n' "$mcp_target"
fi
printf 'Try: update-all --dry-run\n'
printf 'Safety check only: update-all --safety-only --safety-log\n'
printf 'Full unattended safe sweep: update-all --all\n'
