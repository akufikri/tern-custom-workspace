#!/usr/bin/env bash
set -euo pipefail

CONFIG_DIR="${TERN_WORK_CONFIG:-$HOME/.config/tern-work}"
LOCAL_BIN="${HOME}/.local/bin"
OMP_DIR="${OMP_AGENT_DIR:-$HOME/.omp/agent}"
PURGE=0
DRY_RUN=0

usage() {
  cat <<'EOF'
Usage: ./uninstall.sh [options]

Options:
  --purge        also remove config, state and installed omp agents/skill
  --dry-run      show what would be removed without writing files
  -h, --help     show this help

Environment overrides:
  TERN_WORK_CONFIG   config directory (default: ~/.config/tern-work)
  TERN_PLUGIN_DIR    Tern plugin directory (default: auto-detect with `tern plugin dir`)
  OMP_AGENT_DIR      omp agent directory (default: ~/.omp/agent)
  HOME               installation home directory
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --purge) PURGE=1 ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

run() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf 'would run: %s\n' "$*"
  else
    "$@"
  fi
}

tern_plugin_dir() {
  if [[ -n "${TERN_PLUGIN_DIR:-}" ]]; then
    printf '%s\n' "$TERN_PLUGIN_DIR"
    return
  fi
  if command -v tern >/dev/null 2>&1; then
    local detected
    detected="$(tern plugin dir 2>/dev/null | head -n 1 || true)"
    if [[ -n "$detected" ]]; then
      printf '%s\n' "$detected"
      return
    fi
  fi
  case "$(uname -s)" in
    Darwin) printf '%s\n' "$HOME/Library/Application Support/Tern/plugins" ;;
    *) printf '%s\n' "${XDG_CONFIG_HOME:-$HOME/.config}/tern/plugins" ;;
  esac
}

for name in tern-work tern-coordinator tern-worker tern-spawn-worker tern-agent-msg tern-agent-list tern-worker-status; do
  link="$LOCAL_BIN/$name"
  if [[ -L "$link" ]]; then
    target="$(readlink "$link")"
    case "$target" in
      "$CONFIG_DIR/bin/"*) run rm -f "$link" ;;
    esac
  fi
done

plugin_link="$(tern_plugin_dir)"
if [[ -f "$plugin_link/workspace-workbench.path" ]]; then
  run rm -f "$plugin_link/workspace-workbench.path"
fi

if [[ "$PURGE" -eq 1 ]]; then
  for name in funny frontend-w1 backend-w2 qa-w4; do
    [[ -f "$OMP_DIR/agents/$name.md" ]] && run rm -f "$OMP_DIR/agents/$name.md"
  done
  [[ -f "$OMP_DIR/managed-skills/qa-verify/SKILL.md" ]] && run rm -f "$OMP_DIR/managed-skills/qa-verify/SKILL.md"
  if [[ -d "$CONFIG_DIR" ]]; then
    run rm -rf "$CONFIG_DIR"
  fi
  echo "Purged config and omp agents/skill."
else
  echo "Removed links. Kept $CONFIG_DIR and omp agents (use --purge to remove)."
fi

if [[ -z "${TERN_PLUGIN_DIR:-}" ]] && command -v tern >/dev/null 2>&1; then
  if tern plugin reload workspace-workbench >/dev/null 2>&1; then
    echo "Reloaded Tern plugins"
  fi
fi
