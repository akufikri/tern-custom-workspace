# Tern Custom Workspace

<img width="1680" height="1050" alt="image" src="https://github.com/user-attachments/assets/4c26d662-4a8b-4118-956b-80dcb956dcc3" />

A custom Tern workspace layout plus an `omp` multi-agent harness.

It adds:

- **Workspace Workbench** Tern plugin:
  - **Notes** block with Table and Kanban views, CRUD, drag-and-drop, detail modal, and persistent storage.
  - **Git Tracker** block with repository status, branches, ahead/behind, and recent commits.
  - Auto-opens Notes and Git Tracker tabs for a configured workspace session.
- **Agentic harness** for `omp`:
  - A coordinator (`Funny`) that splits work and delegates to frontend, backend, and QA workers.
  - Per-role skill filters and rules.
  - Inter-agent chat through Tern tabs (`tern-agent-msg`).
  - Worker status in Tern tab titles and colors: `WORKING`, `IDLE`, `FINISHED`, `ERROR`.
  - Report templates for QA and the coordinator.
  - Matching global `omp` agent definitions and the `qa-verify` skill.

Everything works with multiple projects through `~/.config/tern-work/projects.json`.

## Requirements

- macOS or Linux
- [Tern](https://stencil.so/tern) with plugin support
- `omp`
- `python3`
- `gh` (GitHub CLI) if your workflow uses GitHub tokens
- These `omp` skills available in your environment: `caveman`, `ponytail`, `gohead`, `unslop`

## Install

```sh
git clone https://github.com/akufikri/tern-custom-workspace.git
cd tern-custom-workspace
./install.sh
```

The installer writes:

- `~/.config/tern-work/` — prompts, rules, report templates, scripts, plugin, and config
- `~/.local/bin/tern-*` — command symlinks
- `~/.omp/agent/agents/` — `funny`, `frontend-w1`, `backend-w2`, `qa-w4`
- `~/.omp/agent/managed-skills/qa-verify/` — QA verification skill
- Tern plugin link `workspace-workbench.path` in Tern's plugin directory

Useful options:

```sh
./install.sh --dry-run
./install.sh --no-omp
./install.sh --no-plugin-link
```

If `~/.config/tern-work/projects.json` already exists, the installer keeps it. Otherwise it copies `config/projects.example.json`.

## Configure a project

Edit `~/.config/tern-work/projects.json`:

```json
{
  "projects": [
    {
      "slug": "demo",
      "name": "Demo",
      "root": "/path/to/your/workspace",
      "github": "your-github-account",
      "git_name": "Your Name",
      "git_email": "you@example.com",
      "session": "Demo",
      "agents": ["frontend-w1", "backend-w2", "qa-w4"]
    }
  ],
  "roles": {
    "frontend-w1": {
      "display": "Frontend-W1",
      "suffix": "FE",
      "role": "Frontend",
      "skills": ["caveman", "ponytail", "unslop"]
    },
    "backend-w2": {
      "display": "BACKEND-W2",
      "suffix": "BE",
      "role": "Backend",
      "skills": ["caveman", "ponytail", "gohead"]
    },
    "qa-w4": {
      "display": "QA-W4",
      "suffix": "QA",
      "role": "QA",
      "skills": ["caveman", "gohead", "qa-verify"]
    }
  }
}
```

Add more objects to `projects` for more workspaces. Each project gets its own Tern session, Notes storage, Git Tracker root, worker tabs, and worker status.

### Optional: per-project GitHub auth with `gh`

The harness exports `GH_TOKEN=$(gh auth token -u "$github")` for coordinator and worker turns. To make plain `git` commands in a project use the same GitHub account, add a project-specific git config and include it by path:

```sh
cat > ~/.gitconfig-demo <<'EOF'
[user]
	name = Your Name
	email = you@example.com
[credential "https://github.com"]
	helper =
	helper = !GH_TOKEN=$(gh auth token -u your-github-account) gh auth git-credential
EOF

git config --global --add includeIf.gitdir:/path/to/your/workspace/.path ~/.gitconfig-demo
```

Use a trailing slash on the `gitdir` path.

## Use

From a project root:

```sh
cd /path/to/your/workspace
tern-work "describe the task or brief"
```

This creates or reuses the project's Tern session, opens a coordinator tab named `Funny`, and stores state under `~/.config/tern-work/state/<slug>/`.

The coordinator starts workers in the same Tern session:

```sh
tern-spawn-worker frontend-w1 "<task>" [folder]
tern-spawn-worker backend-w2 "<task>" [folder]
tern-spawn-worker qa-w4 "<task>" [folder]
```

Worker tab names use the target folder basename and role suffix:

- `frontend-w1` → `FE`
- `backend-w2` → `BE`
- `qa-w4` → `QA`

Examples: `web-FE`, `api-BE`, `web-QA`. Without a folder argument, the project name is used, for example `Demo-FE`.

### Inter-agent chat

```sh
tern-agent-msg coordinator "<message>"
tern-agent-msg backend-w2 "<message>"
tern-agent-list
```

`tern-agent-msg` can target a role key, a role prefix, `coordinator`, or a numeric Tern block id.

### Worker status

Statuses are written to `~/.config/tern-work/state/<slug>/workers.json` and shown in the Tern tab name and color:

- `WORKING` — blue
- `IDLE` — teal
- `FINISHED` — green
- `ERROR` — red

Set manually:

```sh
tern-worker-status frontend-w1 WORKING
tern-worker-status frontend-w1 FINISHED
```

The spawn and message scripts update status automatically.

### Auto-open workspace tabs

When a Tern session contains panes from a project root, the plugin opens:

- `Notes`
- `Git Tracker`

If the tabs are missing, reload the plugin or switch to the session; the plugin timer checks the current session and opens what is missing.

## Report templates

Templates live in `~/.config/tern-work/templates/`:

- `report-format.md` — canonical format and rules
- `report-qa.md` — QA report to coordinator
- `report-coordinator.md` — coordinator report to user

Format:

```text
STATUS : FIX, FEAT

Demo
[FIX] nama task
```

Rules:

- Natural language, detailed but not overly technical.
- `STATUS` lists every status present in the report.
- Task line format: `[STATUS] nama task`.
- If total tasks are 1-2, split details into 2-4 small points.
- If total tasks are 3+, keep the task list concise.
- When sending through `tern-agent-msg`, separate lines with ` | ` because newlines are flattened.

## Commands

Installed under `~/.local/bin/`:

| Command | Purpose |
| --- | --- |
| `tern-work "<brief>"` | Create or reuse a project session and coordinator |
| `tern-coordinator` | Coordinator entrypoint used by `tern-work` |
| `tern-worker <role> [parent]` | Worker entrypoint used inside a Tern tab |
| `tern-spawn-worker <role> "<task>" [folder]` | Spawn a worker tab in the project session |
| `tern-agent-msg <target> "<message>"` | Send a message to another agent tab |
| `tern-agent-list` | Show coordinator, workers, block ids and statuses |
| `tern-worker-status <role> <STATUS>` | Update a worker status |

Scripts resolve the project from `WORK_SLUG` or the longest matching path under `projects.json` roots, so they work from subdirectories too.

## Custom `omp` agents

Installed globally:

- `~/.omp/agent/agents/funny.md`
- `~/.omp/agent/agents/frontend-w1.md`
- `~/.omp/agent/agents/backend-w2.md`
- `~/.omp/agent/agents/qa-w4.md`
- `~/.omp/agent/managed-skills/qa-verify/SKILL.md`

`funny` can spawn the other three agents through `omp`'s `task` tool. For that nested delegation to work, `~/.omp/agent/config.yml` needs:

```yaml
task:
  maxRecursionDepth: 2
```

## Tern plugin details

Location: `~/.config/tern-work/plugins/workspace-workbench/`

- `plugin.toml` — plugin and block manifest
- `host.luau` — Notes and Git Tracker blocks
- `window.luau` — workspace tab detection, auto-open, palette commands, worker status colors
- `workbench.css` — surface styling

Notes data is stored in Tern's plugin KV storage, namespaced by project slug. Git Tracker is read-only and scans direct child Git repositories under the project root.

Reload manually:

```sh
tern plugin reload workspace-workbench
```

Check status:

```sh
tern plugin list
```

## Uninstall

```sh
./uninstall.sh
```

This removes command symlinks and the plugin link. Use `--purge` to also remove installed config, state, and `omp` agents/skill:

```sh
./uninstall.sh --purge
```

## Troubleshooting

- **Plugin not listed:** confirm `workspace-workbench.path` exists in the Tern plugin directory (`tern plugin dir`) and points to `~/.config/tern-work/plugins/workspace-workbench`, then run `tern plugin reload workspace-workbench`.
- **Notes/Git Tracker did not auto-open:** switch to the project session in Tern and wait a moment; the plugin checks the active session every 500ms. Reload the plugin if needed.
- **Git identity or auth is wrong:** check `git config --show-origin user.name`, `git config --show-origin user.email`, and verify `git credential fill` returns the account from `gh auth token -u <account>`.
- **Worker command fails:** verify the `projects.json` root matches the current directory prefix, the role is in the project's `agents` list, and `projects.json` is valid JSON.
- **`omp` cannot find custom agents:** verify the agent files are in `~/.omp/agent/agents/` and run `omp render-system --tool task`.
