#!/usr/bin/env bash
# install.sh — Quick installer for Claude agents kit
#
# Usage:
#   bash scripts/install.sh --global               # Install generic agents to ~/.claude/
#   bash scripts/install.sh --project /path/to/proj # Install full kit to project

set -euo pipefail

GLOBAL_INSTALL=false
PROJECT_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --global)     GLOBAL_INSTALL=true; shift ;;
    --project)    PROJECT_PATH="$2"; shift 2 ;;
    *)            echo "Unknown option: $1"; exit 1 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AGENTS_DIR="$SCRIPT_DIR/.claude/agents"
COMMANDS_DIR="$SCRIPT_DIR/.claude/commands"
HOOKS_DIR="$SCRIPT_DIR/.claude/hooks"
SCRIPTS_DIR="$SCRIPT_DIR/scripts"

if [[ "$GLOBAL_INSTALL" == true ]]; then
  echo "📦 Installing generic agents to ~/.claude/agents/"
  mkdir -p ~/.claude/agents

  for agent in planner code-reviewer grader researcher; do
    if [[ -f "$AGENTS_DIR/$agent.md" ]]; then
      cp "$AGENTS_DIR/$agent.md" ~/.claude/agents/
      echo "  ✅ Installed $agent"
    fi
  done

  echo ""
  echo "Generic agents installed globally. Use in any project:"
  echo "  claude /invoke planner \"Your task description\""
  echo "  claude /invoke code-reviewer \"Review PR #42\""

elif [[ -n "$PROJECT_PATH" ]]; then
  echo "📦 Installing full kit to $PROJECT_PATH"
  echo ""

  # ── Directories ─────────────────────────────────────────────────────────────
  mkdir -p \
    "$PROJECT_PATH/.claude/agents" \
    "$PROJECT_PATH/.claude/commands" \
    "$PROJECT_PATH/.claude/hooks" \
    "$PROJECT_PATH/scripts"

  # ── Agents ──────────────────────────────────────────────────────────────────
  cp "$AGENTS_DIR"/*.md "$PROJECT_PATH/.claude/agents/"
  echo "  ✅ Installed 9 agents (.claude/agents/)"

  # ── Commands ────────────────────────────────────────────────────────────────
  cp "$COMMANDS_DIR"/*.md "$PROJECT_PATH/.claude/commands/"
  echo "  ✅ Installed commands: pick-next, new-task, daily-plan, sync-plan"

  # ── Hooks ───────────────────────────────────────────────────────────────────
  cp "$HOOKS_DIR"/*.sh "$PROJECT_PATH/.claude/hooks/"
  chmod +x "$PROJECT_PATH/.claude/hooks"/*.sh
  echo "  ✅ Installed hooks: validate-branch-state, pre-push-validate, sync-agents"

  # ── Scripts ─────────────────────────────────────────────────────────────────
  for script in \
    gh_board_status.sh \
    gh_issue_transition.sh \
    validate-issue-sync.sh \
    cleanup_after_merge.sh \
    unblock-dependent-issues.sh \
    gh-relationship-query.sh \
    gh-relationship-set.sh \
    gh-dependency-extract.sh \
    gh-dependency-extract-all.sh \
    gh-dependency-migrate.sh \
    sync-agents-docs.sh; do
    if [[ -f "$SCRIPTS_DIR/$script" ]]; then
      cp "$SCRIPTS_DIR/$script" "$PROJECT_PATH/scripts/"
      chmod +x "$PROJECT_PATH/scripts/$script"
    fi
  done
  echo "  ✅ Installed scripts (gh_issue_transition, validate-issue-sync, cleanup_after_merge, +7 more)"

  # ── Configuration ───────────────────────────────────────────────────────────
  if [[ ! -f "$PROJECT_PATH/.claude/workflow.config" ]]; then
    cp "$SCRIPT_DIR/.claude/workflow.config.example" "$PROJECT_PATH/.claude/workflow.config"
    echo "  ✅ Created .claude/workflow.config (fill in your GITHUB_REPO and GITHUB_PROJECT_NUMBER)"
  else
    echo "  ℹ️  .claude/workflow.config already exists — skipped"
  fi

  # ── Git config ──────────────────────────────────────────────────────────────
  if git -C "$PROJECT_PATH" rev-parse --git-dir > /dev/null 2>&1; then
    git -C "$PROJECT_PATH" config merge.ff false
    echo "  ✅ Set git merge.ff=false (always create merge commits)"
  fi

  # ── Git hooks ───────────────────────────────────────────────────────────────
  GIT_HOOKS_DIR="$PROJECT_PATH/.git/hooks"
  if [[ -d "$GIT_HOOKS_DIR" ]]; then
    # pre-commit: validate branch state + structure
    if [[ ! -f "$GIT_HOOKS_DIR/pre-commit" ]]; then
      cat > "$GIT_HOOKS_DIR/pre-commit" <<'EOF'
#!/usr/bin/env bash
bash "$(git rev-parse --show-toplevel)/.claude/hooks/validate-branch-state.sh"
EOF
      chmod +x "$GIT_HOOKS_DIR/pre-commit"
      echo "  ✅ Installed .git/hooks/pre-commit (validate-branch-state)"
    else
      echo "  ℹ️  .git/hooks/pre-commit already exists — skipped"
    fi

    # post-commit: sync AGENTS.md from CLAUDE.md
    if [[ ! -f "$GIT_HOOKS_DIR/post-commit" ]]; then
      cat > "$GIT_HOOKS_DIR/post-commit" <<'EOF'
#!/usr/bin/env bash
bash "$(git rev-parse --show-toplevel)/.claude/hooks/sync-agents.sh"
EOF
      chmod +x "$GIT_HOOKS_DIR/post-commit"
      echo "  ✅ Installed .git/hooks/post-commit (sync-agents)"
    else
      echo "  ℹ️  .git/hooks/post-commit already exists — skipped"
    fi

    # pre-push: validate sync + auto-unblock
    if [[ ! -f "$GIT_HOOKS_DIR/pre-push" ]]; then
      cat > "$GIT_HOOKS_DIR/pre-push" <<'EOF'
#!/usr/bin/env bash
bash "$(git rev-parse --show-toplevel)/.claude/hooks/pre-push-validate.sh"
EOF
      chmod +x "$GIT_HOOKS_DIR/pre-push"
      echo "  ✅ Installed .git/hooks/pre-push (validate-sync + auto-unblock)"
    else
      echo "  ℹ️  .git/hooks/pre-push already exists — skipped"
    fi
  fi

  # ── Add workflow.config to .gitignore ───────────────────────────────────────
  GITIGNORE="$PROJECT_PATH/.gitignore"
  if ! grep -q "workflow.config" "$GITIGNORE" 2>/dev/null; then
    echo "" >> "$GITIGNORE"
    echo "# Claude agents kit — project-specific config (contains IDs)" >> "$GITIGNORE"
    echo ".claude/workflow.config" >> "$GITIGNORE"
    echo "  ✅ Added .claude/workflow.config to .gitignore"
  fi

  echo ""
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo "✅ Claude agents kit installed to $PROJECT_PATH"
  echo ""
  echo "Next steps:"
  echo "  1. Edit .claude/workflow.config:"
  echo "       GITHUB_REPO=\"owner/repo\""
  echo "       GITHUB_PROJECT_NUMBER=1"
  echo ""
  echo "  2. (Optional) Create GitHub labels for status tracking:"
  echo "       for label in ready in-progress review blocked needs-human done; do"
  echo "         gh label create \"status:\$label\" --repo owner/repo"
  echo "       done"
  echo ""
  echo "  3. Customize agents in .claude/agents/ for your project domain"
  echo ""
  echo "  4. Test the workflow:"
  echo "       bash scripts/gh_issue_transition.sh 1 in-progress"
  echo "       bash scripts/validate-issue-sync.sh"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

else
  echo "Usage: bash scripts/install.sh [--global | --project /path]"
  echo ""
  echo "Examples:"
  echo "  bash scripts/install.sh --global                   # Generic agents to ~/.claude/"
  echo "  bash scripts/install.sh --project /path/to/proj   # Full kit to project"
fi
