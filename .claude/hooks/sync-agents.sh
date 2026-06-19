#!/usr/bin/env bash
# sync-agents.sh — Synchronize AGENTS.md from CLAUDE.md (single source of truth)
#
# Runs automatically as a post-commit hook.
# Can also be invoked manually:
#   bash .claude/hooks/sync-agents.sh [--check|--force]
#
# Policy: AGENTS.md is a verbatim copy of CLAUDE.md in each directory.
# NEVER edit AGENTS.md directly — edit CLAUDE.md instead.

set -euo pipefail

REPO_ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$REPO_ROOT"

MODE="${1:-auto}"
CHECK_ONLY=false
[[ "$MODE" == "--check" ]] && CHECK_ONLY=true

SYNC_CHANGES=()
SYNC_WARNINGS=()
DIVERGED=()

# Find all CLAUDE.md files in the repo (excluding .git)
mapfile -t claude_files < <(find . -name "CLAUDE.md" -not -path "./.git/*" 2>/dev/null | sort)

if [[ ${#claude_files[@]} -eq 0 ]]; then
  exit 0
fi

for claude_file in "${claude_files[@]}"; do
  agents_file="${claude_file%CLAUDE.md}AGENTS.md"

  if [[ ! -f "$agents_file" ]]; then
    if [[ "$CHECK_ONLY" != true ]]; then
      cp "$claude_file" "$agents_file"
      SYNC_CHANGES+=("created $agents_file")
    else
      SYNC_WARNINGS+=("AGENTS.md missing: $agents_file")
    fi
    continue
  fi

  if diff -q "$claude_file" "$agents_file" > /dev/null 2>&1; then
    continue
  fi

  if [[ "$MODE" == "--force" || "$MODE" == "auto" ]]; then
    if [[ "$CHECK_ONLY" != true ]]; then
      cp "$claude_file" "$agents_file"
      SYNC_CHANGES+=("synced $agents_file")
    else
      DIVERGED+=("$agents_file (content differs from $claude_file)")
    fi
  else
    DIVERGED+=("$agents_file (content differs, use --force to sync)")
  fi
done

if [[ "$MODE" != "auto" ]] || [[ ${#SYNC_CHANGES[@]} -gt 0 ]] || [[ ${#SYNC_WARNINGS[@]} -gt 0 ]]; then
  [[ "$MODE" != "auto" ]] && echo "=== AGENTS.md Sync Status ==="

  for change in "${SYNC_CHANGES[@]}"; do
    echo "  synced: $change"
  done
  for warn in "${SYNC_WARNINGS[@]}"; do
    echo "  ⚠ $warn"
  done
  for div in "${DIVERGED[@]}"; do
    echo "  ⚠ $div"
  done

  [[ "$MODE" != "auto" ]] && echo ""
fi

[[ "$CHECK_ONLY" == true ]] && exit 0
exit 0
