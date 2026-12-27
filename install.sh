#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
target="$HOME/.local/bin/update-all"
mcp_target="$HOME/.local/bin/update-all-mcp"
skill_target=""
usage='Usage: ./install.sh [--codex-skill | --claude-skill | --agy-skill]'

case "${1:-}" in
  --codex-skill) skill_target="${CODEX_HOME:-$HOME/.codex}/skills/update-all" ;;
  --claude-skill) skill_target="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills/update-all" ;;
  --agy-skill) skill_target="$HOME/.gemini/config/skills/update-all" ;;
  "") ;;
  -h|--help) printf '%s\n' "$usage"; exit 0 ;;
  *) printf '%s\n' "$usage" >&2; exit 2 ;;
esac
if [ "$#" -gt 1 ]; then
  printf '%s\n' "$usage" >&2
  exit 2
fi

if [ -n "$skill_target" ]; then
  skill_source="$repo_dir/skills/update-all"
  [ -f "$skill_source/SKILL.md" ] || { printf 'Missing bundled skill.\n' >&2; exit 1; }
  if [ -e "$skill_target" ] || [ -L "$skill_target" ]; then
    if ! cmp -s "$skill_source/SKILL.md" "$skill_target/SKILL.md"; then
      printf 'Existing skill differs. Review %s before replacing it.\n' "$skill_target" >&2
      exit 1
    fi
  else
    mkdir -p "${skill_target%/*}"
    ln -s "$skill_source" "$skill_target"
  fi
  printf 'Skill available at %s\n' "$skill_target"
fi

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
printf 'Unattended sweep with cleanup: update-all --all --non-interactive\n'
