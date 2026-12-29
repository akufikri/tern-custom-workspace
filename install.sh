#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${TERN_WORK_CONFIG:-$HOME/.config/tern-work}"
LOCAL_BIN="${HOME}/.local/bin"
OMP_DIR="${OMP_AGENT_DIR:-$HOME/.omp/agent}"
PLUGIN_DIR="$CONFIG_DIR/plugins/workspace-workbench"
DRY_RUN=0
WITH_OMP=1
WITH_PLUGIN_LINK=1
STAMP="$(date +%Y%m%d-%H%M%S)"

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --dry-run          show what would be installed without writing files
  --no-omp           skip omp custom agents and the qa-verify skill
  --no-plugin-link   skip linking the Tern plugin into Tern's plugin directory
  -h, --help         show this help

Environment overrides:
  TERN_WORK_CONFIG   config directory (default: ~/.config/tern-work)
  TERN_PLUGIN_DIR    Tern plugin directory (default: auto-detect with `tern plugin dir`)
  OMP_AGENT_DIR      omp agent directory (default: ~/.omp/agent)
  HOME               installation home directory
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --no-omp) WITH_OMP=0 ;;
    --no-plugin-link) WITH_PLUGIN_LINK=0 ;;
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

copy_file() {
  local src="$1" dest="$2" mode="${3:-644}"
  [[ -f "$src" ]] || { echo "missing source file: $src" >&2; exit 1; }
  run mkdir -p "$(dirname "$dest")"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf 'would copy: %s -> %s\n' "$src" "$dest"
  else
    install -m "$mode" "$src" "$dest"
  fi
}

ensure_projects_config() {
  local dest="$CONFIG_DIR/projects.json"
  local example="$REPO_DIR/config/projects.example.json"
  if [[ -f "$dest" ]]; then
    echo "keeping existing: $dest"
    return
  fi
  copy_file "$example" "$dest" 644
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

echo "Installing Tern Custom Workspace into $CONFIG_DIR"

# Config files: prompts, rules and templates.
copy_file "$REPO_DIR/config/coordinator.md" "$CONFIG_DIR/coordinator.md" 644
copy_file "$REPO_DIR/config/work-rules.md" "$CONFIG_DIR/work-rules.md" 644
copy_file "$REPO_DIR/config/omp.yml" "$CONFIG_DIR/omp.yml" 644
for src in "$REPO_DIR"/config/rules/*.md; do
  copy_file "$src" "$CONFIG_DIR/rules/$(basename "$src")" 644
done
for src in "$REPO_DIR"/config/templates/*.md; do
  copy_file "$src" "$CONFIG_DIR/templates/$(basename "$src")" 644
done
ensure_projects_config

# Harness scripts + command symlinks.
run mkdir -p "$CONFIG_DIR/bin" "$LOCAL_BIN"
for src in "$REPO_DIR"/bin/tern-*; do
  name="$(basename "$src")"
  copy_file "$src" "$CONFIG_DIR/bin/$name" 755
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf 'would link: %s -> %s\n' "$CONFIG_DIR/bin/$name" "$LOCAL_BIN/$name"
  else
    ln -sfn "$CONFIG_DIR/bin/$name" "$LOCAL_BIN/$name"
  fi
done

# Tern plugin files.
copy_file "$REPO_DIR/plugin/workspace-workbench/plugin.toml" "$PLUGIN_DIR/plugin.toml" 644
copy_file "$REPO_DIR/plugin/workspace-workbench/host.luau" "$PLUGIN_DIR/host.luau" 644
copy_file "$REPO_DIR/plugin/workspace-workbench/window.luau" "$PLUGIN_DIR/window.luau" 644
copy_file "$REPO_DIR/plugin/workspace-workbench/workbench.css" "$PLUGIN_DIR/workbench.css" 644

if [[ "$WITH_PLUGIN_LINK" -eq 1 ]]; then
  plugin_link="$(tern_plugin_dir)"
  echo "Linking plugin into $plugin_link"
  run mkdir -p "$plugin_link"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf 'would write: %s/workspace-workbench.path\n' "$plugin_link"
  else
    printf '%s\n' "$PLUGIN_DIR" > "$plugin_link/workspace-workbench.path"
  fi
  if [[ -z "${TERN_PLUGIN_DIR:-}" ]] && command -v tern >/dev/null 2>&1; then
    if tern plugin reload workspace-workbench >/dev/null 2>&1; then
      echo "Reloaded workspace-workbench in Tern"
    else
      echo "Open or restart Tern to load workspace-workbench"
    fi
  fi
fi

if [[ "$WITH_OMP" -eq 1 ]]; then
  run mkdir -p "$OMP_DIR/agents" "$OMP_DIR/managed-skills/qa-verify"
  for src in "$REPO_DIR"/omp/agents/*.md; do
    copy_file "$src" "$OMP_DIR/agents/$(basename "$src")" 644
  done
  copy_file "$REPO_DIR/omp/skills/qa-verify/SKILL.md" "$OMP_DIR/managed-skills/qa-verify/SKILL.md" 644
  if [[ -f "$OMP_DIR/config.yml" ]] && ! grep -q 'maxRecursionDepth' "$OMP_DIR/config.yml"; then
    echo "Note: add 'task.maxRecursionDepth: 2' to $OMP_DIR/config.yml for nested omp agents"
  fi
fi

echo
echo "Installed."
echo "Next:"
echo "  1. Edit $CONFIG_DIR/projects.json with your project root, GitHub account and git identity."
echo "  2. cd <project-root> && tern-work \"your task brief\""
echo "  3. Check tabs with: tern ls"
