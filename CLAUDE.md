# CLAUDE.md — Claude Agents Kit

This is the **Claude Agents Kit** — a reusable starter kit for setting up Claude agent infrastructure in any software project.

## What's included

```
.claude/
├── agents/          # 9 role-specific agent definitions
├── commands/        # Slash commands (pick-next, new-task, daily-plan, sync-plan)
├── hooks/           # Git hooks (validate-branch-state, pre-push, sync-agents)
└── workflow.config.example  # Configuration template

scripts/
├── gh_issue_transition.sh      # CORE: single entry point for status changes
├── gh_board_status.sh          # GitHub Projects v2 board sync (GraphQL)
├── validate-issue-sync.sh      # Detect/fix label↔board desync
├── cleanup_after_merge.sh      # Post-merge worktree + branch cleanup
├── unblock-dependent-issues.sh # Auto-unblock when dependencies are done
├── gh-relationship-query.sh    # Query issue relationships (GraphQL)
├── gh-relationship-set.sh      # Set issue relationships (GraphQL)
├── gh-dependency-extract.sh    # Extract text-based dependencies
├── gh-dependency-extract-all.sh
├── gh-dependency-migrate.sh    # Migrate text deps → native relationships
├── sync-agents-docs.sh         # Manual AGENTS.md sync wrapper
└── install.sh                  # Installer

.github/workflows/
└── ci.yml.example              # CI template (ruff + pytest)
```

---

## Installation

```bash
# Install full kit to your project
bash scripts/install.sh --project /path/to/your-project

# Install generic agents globally (no project-specific scripts)
bash scripts/install.sh --global
```

After installing, edit `.claude/workflow.config` with your repo details.

---

## GitHub Projects Workflow

### Issue status tracking

States form a linear flow with one exception (blocked):

```
ready → in-progress → review → done
                   ↘ blocked → (auto-unblocks) → ready
```

**CRITICAL RULE:** Never use `gh issue edit --add-label status:*` directly.
Always use the single entry point:

```bash
bash scripts/gh_issue_transition.sh <issue_number> <status>
```

Valid statuses: `ready` | `in-progress` | `review` | `blocked` | `needs-human` | `done`

This script atomically:
1. Removes old status labels
2. Adds new status label
3. Syncs GitHub Projects v2 board via GraphQL
4. Opens/closes the issue (done = closed)

### Issue sync validation

```bash
bash scripts/validate-issue-sync.sh          # Report problems
bash scripts/validate-issue-sync.sh --fix    # Auto-fix
```

Runs automatically on every `git push` (pre-push hook, Check 5).

---

## Branch + Git Workflow

### Branch naming convention

```
feature/<description>   # New functionality
fix/<description>       # Bug fix
chore/<description>     # Maintenance
```

For task-tracked projects with phases:
```
feature/P2-reddit-expansion
fix/P7-forum-activation
```

### Merge policy

```ini
[merge]
    ff = false   # Always create merge commits, even for fast-forwards
```

**Why:** Merge commits keep branches visible in `git log --graph` and allow precise rollbacks with `git revert -m1 <merge-commit>`. Without this, fast-forward merges flatten history.

**Configured automatically** by `install.sh`. To set manually:
```bash
git config merge.ff false
```

### Commit rules

- **NEVER** commit directly to `main` (except docs sync)
- Always create branches from `origin/main`, not from local `main`
- Commit message format: `type(scope): description` (feat, fix, docs, refactor, test, chore)

### Worktrees (for parallel tasks)

```bash
# Start a new task in an isolated worktree
git fetch origin
git checkout -b feature/my-task origin/main
git worktree add .claude/worktrees/my-task feature/my-task

# Work in the worktree
cd .claude/worktrees/my-task

# After PR is merged, clean up
bash scripts/cleanup_after_merge.sh feature/my-task
```

---

## Grader Workflow (PR Review)

When the `grader` agent approves a PR:

```bash
# CORRECT: merge with commit (preserves history)
gh pr merge <number> --merge

# WRONG: never squash (loses commit structure)
# gh pr merge <number> --squash
```

Post-merge cleanup:
```bash
bash scripts/cleanup_after_merge.sh <branch_name>
bash scripts/gh_issue_transition.sh <issue_number> done
```

---

## Dependency Management

### Declare dependencies in issue body

```markdown
Bloqueado por #XX
Blocked by #XX
```

### Set native GitHub relationships

```bash
# Mark #46 as blocked by #35
bash scripts/gh-relationship-set.sh 46 35 blocked-by

# Query what's blocking #46
bash scripts/gh-relationship-query.sh 46 --blocked-by
```

### Auto-unblock

When you push, the pre-push hook (Check 6) auto-transitions `blocked → ready` for any issue whose blockers are all `done`:

```bash
# Manual trigger
bash scripts/unblock-dependent-issues.sh
bash scripts/unblock-dependent-issues.sh --dry-run  # Preview
```

### Migrate text dependencies → native

```bash
bash scripts/gh-dependency-extract.sh > deps.csv
bash scripts/gh-dependency-migrate.sh deps.csv --dry-run
bash scripts/gh-dependency-migrate.sh deps.csv
```

---

## AGENTS.md Auto-Sync

`AGENTS.md` is auto-generated from `CLAUDE.md` on every `git commit` (post-commit hook).

**NEVER edit `AGENTS.md` directly** — edit `CLAUDE.md` instead.

```bash
bash scripts/sync-agents-docs.sh           # Manual sync
bash scripts/sync-agents-docs.sh --check   # Check status
bash scripts/sync-agents-docs.sh --force   # Force (override manual edits)
```

---

## Available Agents

| Agent | Role |
|---|---|
| `planner` | Decomposes tasks into issues, routes to specialists — does NOT write code |
| `backend-dev` | Python/FastAPI/API implementation |
| `database-dev` | PostgreSQL/migrations/query optimization |
| `frontend-dev` | Web dashboards, HTML, templates |
| `test-engineer` | pytest, fixtures, coverage |
| `devops` | CI/CD, Docker, deployment |
| `code-reviewer` | Read-only PR review — audits diffs for bugs/security |
| `grader` | Evaluates PRs against rubric — approves or requests changes |
| `researcher` | Read-only — searches docs and benchmarks |

---

## Slash Commands

| Command | Description |
|---|---|
| `/pick-next [role]` | Find the highest-priority ready issue for that role and execute it |
| `/new-task [description]` | Create a well-structured GitHub issue |
| `/daily-plan` | Morning standup — overview of tasks and priorities |
| `/sync-plan` | Cross-reference master plan document ↔ GitHub issues |
