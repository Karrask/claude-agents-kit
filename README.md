# Claude Agents Kit — Reusable Infrastructure for Claude Projects

A modular, reusable starter kit for setting up Claude agent infrastructure in any software project. This kit provides:

- **9 pre-configured agent templates** (planner, code-reviewer, grader, researcher, and domain-specific agents)
- **3 command/skill templates** (pick-next, new-task, daily-plan) for orchestrating work
- **Git workflow hooks** for enforcing branch conventions and preventing common mistakes
- **Helper scripts** for syncing project status with GitHub Projects v2

## Quick Start

### Option 1: Copy agents to your global `~/.claude/agents/`

Copy the generic agents to your global Claude configuration. These work with any project:

```bash
cp .claude/agents/planner.md ~/.claude/agents/
cp .claude/agents/code-reviewer.md ~/.claude/agents/
cp .claude/agents/grader.md ~/.claude/agents/
cp .claude/agents/researcher.md ~/.claude/agents/
```

### Option 2: Set up a new project with full infrastructure

Copy the entire `.claude/` directory to your project:

```bash
cp -r .claude/ /path/to/your/project/
cp -r scripts/ /path/to/your/project/
```

Then customize:
1. Agents: Edit `.claude/agents/*.md` to reference your project/repo name
2. Hooks: Run `.claude/hooks/install-hooks.sh` (or link them to `.git/hooks/`)
3. Scripts: Update `scripts/gh_board_status.sh` with your GitHub project ID

## Directory Structure

```
claude-agents-kit/
  README.md                           # This file
  
  .claude/
    agents/                           # Pre-configured agent templates
      planner.md                      # Architecture & planning (generic)
      code-reviewer.md                # Code audit (generic)
      grader.md                       # PR evaluation (generic)
      researcher.md                   # Technical research (generic)
      backend-dev.md                  # Python/FastAPI specialist
      database-dev.md                 # PostgreSQL/migrations specialist
      frontend-dev.md                 # Web UI/Jinja2 specialist
      test-engineer.md                # QA & testing specialist
      devops.md                       # Infrastructure specialist
      
    commands/                         # Orchestration commands
      pick-next.md                    # Find next issue & execute with right agent
      new-task.md                     # Create GitHub issue from description
      daily-plan.md                   # Launch agents in parallel by priority
      
    hooks/                            # Git workflow validation
      validate-branch-state.sh        # Pre-commit: prevent common mistakes
      pre-push-validate.sh            # Pre-push: check divergence & scope
      validate-structure.sh           # Project structure rules (ADR 0006 style)
      
  scripts/
    install.sh                        # Quick installer script
    gh_board_status.sh                # Sync GitHub Projects v2 Status field
```

## Agents Overview

### Generic agents (domain-agnostic)
- **planner** — Decomposes requirements into GitHub issues, detects dependencies
- **code-reviewer** — Audits PRs for bugs, security, technical debt, plan coherence
- **grader** — Evaluates PRs against rubric; approves/requests-changes
- **researcher** — Investigates technologies, benchmarks, best practices

### Domain-specific agents (customize for your tech stack)
- **backend-dev** — Python/FastAPI: APIs, scraping, data pipelines
- **database-dev** — PostgreSQL: schema, migrations, query optimization
- **frontend-dev** — Web UI: Jinja2/HTML, dashboards, forms
- **test-engineer** — pytest: fixtures, E2E tests, coverage
- **devops** — CI/CD, Docker, deployment, infrastructure

## Customization Guide

### 1. Adapting agents for your project

Edit `.claude/agents/*.md` frontmatter:
```yaml
name: backend-dev
description: Python/FastAPI specialist for <YOUR_PROJECT>
model: claude-sonnet-4-6
tools: [Read, Edit, Write, Bash, Grep]
```

Replace project-specific references:
```bash
# Instead of:
Repo: Karrask/autodiag-ai
Stack: E5 embeddings, pgvector, Python FastAPI

# Write:
Repo: <owner>/<repo>
Stack: <your stack>
```

### 2. Setting up Git hooks

```bash
cd /path/to/your/project
bash .claude/hooks/install-hooks.sh
# or manually:
ln -s ../../.claude/hooks/validate-branch-state.sh .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit
```

### 3. Configuring GitHub Projects v2 integration

Edit `scripts/gh_board_status.sh`:
```bash
# Replace with your project ID
PROJECT_ID="PVT_..."  # Get via: gh project list --owner <owner> --json number,id
REPO="<owner>/<repo>"
```

Test:
```bash
bash scripts/gh_board_status.sh 123 done
```

## Usage Examples

### Use the generic agents globally

```bash
# In ANY project, spawn the planner agent
claude /invoke planner "Break down Phase 2 into concrete issues"

# Review a PR with code-reviewer
claude /invoke code-reviewer "Review PR #42 for bugs and security issues"

# Grade a PR with grader
claude /invoke grader "Evaluate PR #42 against the rubric"
```

### Use commands in your project

```bash
# Find the next high-priority issue and work on it
/pick-next backend-dev

# Create a new GitHub issue from a description
/new-task "Implement user authentication with OAuth2"

# Plan the day: launch agents for all ready issues
/daily-plan
```

### Use the orchestration workflow

```bash
# Typical flow:
1. /pick-next backend-dev      # Find & work on next backend task
2. (agent works on task)
3. gh pr create                # Open PR when done
4. /invoke grader              # Get automated PR evaluation
5. gh pr merge                 # Merge after approval
```

## File Format

### Agent files (`.claude/agents/*.md`)

```yaml
---
name: agent-name
description: Short description of role and scope
model: claude-opus-4-7  # or claude-sonnet-4-6
tools: [Read, Bash, WebSearch, ...]
---

## Your mission
[What the agent does]

## Project context
[Required context/reference info]

## Key commands
[Common shell commands the agent will use]

## Protocol at completion
[What the agent reports at the end]
```

### Command files (`.claude/commands/*.md`)

Same format as agents, but used for orchestration commands that call multiple subagents or coordinate workflow.

### Git hooks (`.claude/hooks/*.sh`)

Bash scripts that run automatically:
- `pre-commit`: Validate before staging changes
- `pre-push`: Validate before pushing to remote
- Both should `exit 0` (OK) or `exit 1` (FAIL) to block the operation

## Best Practices

### Branch Workflow
```bash
# Create a branch for each task/issue
git fetch origin && git checkout -b feature/my-task origin/main

# Use a worktree for parallel work
git worktree add .claude/worktrees/feature/my-task feature/my-task

# Commit with conventional message
git commit -m "feat: description of what was added"

# Push and open PR
git push -u origin feature/my-task && gh pr create
```

### Issue Lifecycle
```
1. Issue created (status:ready)
   ↓
2. Picked up by agent (status:in-progress)
   ↓
3. PR opened (status:review)
   ↓
4. Graded & approved (status:review → done)
   ↓
5. Merged to main
```

### Labeling Convention
```
role:backend-dev         # Agent responsible
phase:P2,P3,P4          # Related roadmap phase
area:data,api,frontend  # Area of codebase
priority:P1,P2,P3       # Priority in backlog
status:ready,in-progress,review,blocked,done
```

## Troubleshooting

### Hooks aren't running

Check `.git/hooks/` is writable and executable:
```bash
ls -la .git/hooks/
chmod +x .git/hooks/pre-commit
```

### Agents can't find the repo

Set `$REPO` environment variable:
```bash
export REPO="owner/repo"
```

Or hardcode in the agent files during customization.

### GitHub Projects v2 sync fails

Verify your token has `project:read,write` scopes:
```bash
gh auth status  # Check scopes
gh project list --owner <owner>
```

## License

These templates are provided as-is and can be freely adapted for any project. Attribution appreciated but not required.

## Further Reading

- Claude Code documentation: https://docs.anthropic.com/agents
- GitHub Projects v2 API: https://docs.github.com/en/issues/planning-and-tracking-with-projects/automating-your-project/using-the-api-with-projects
- Conventional Commits: https://www.conventionalcommits.org/
