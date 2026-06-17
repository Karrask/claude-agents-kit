#!/usr/bin/env bash
# install.sh — Quick installer for Claude agents kit
# Usage: bash scripts/install.sh [--global] [--project /path]

set -euo pipefail

GLOBAL_INSTALL=false
PROJECT_PATH=""

# Parse arguments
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
  echo "Generic agents installed globally. You can now use them in any project:"
  echo "  claude /invoke planner \"Your task description\""
  echo "  claude /invoke code-reviewer \"Review PR #42\""

elif [[ -n "$PROJECT_PATH" ]]; then
  echo "📦 Installing full kit to $PROJECT_PATH"
  mkdir -p "$PROJECT_PATH/.claude/agents" "$PROJECT_PATH/.claude/commands" "$PROJECT_PATH/.claude/hooks"

  # Copy agents
  cp "$AGENTS_DIR"/*.md "$PROJECT_PATH/.claude/agents/"
  echo "  ✅ Installed 9 agents"

  # Copy commands
  cp "$COMMANDS_DIR"/*.md "$PROJECT_PATH/.claude/commands/"
  echo "  ✅ Installed 3 commands"

  # Copy hooks
  cp "$HOOKS_DIR"/*.sh "$PROJECT_PATH/.claude/hooks/"
  chmod +x "$PROJECT_PATH/.claude/hooks"/*.sh
  echo "  ✅ Installed hooks"

  # Copy scripts
  mkdir -p "$PROJECT_PATH/scripts"
  cp "$SCRIPT_DIR/scripts/gh_board_status.sh" "$PROJECT_PATH/scripts/"
  chmod +x "$PROJECT_PATH/scripts/gh_board_status.sh"
  echo "  ✅ Installed scripts"

  echo ""
  echo "Next steps:"
  echo "  1. Customize agents in $PROJECT_PATH/.claude/agents/ (replace project references)"
  echo "  2. Set up git hooks: cd $PROJECT_PATH && ln -s ../../.claude/hooks/validate-branch-state.sh .git/hooks/pre-commit"
  echo "  3. Configure GitHub board: edit scripts/gh_board_status.sh with your PROJECT_ID and FIELD_ID"
  echo "  4. Test: cd $PROJECT_PATH && /pick-next backend-dev"

else
  echo "Usage: bash scripts/install.sh [--global | --project /path]"
  echo ""
  echo "Examples:"
  echo "  bash scripts/install.sh --global                  # Install generic agents to ~/.claude/"
  echo "  bash scripts/install.sh --project /path/to/proj   # Install full kit to project"
fi
