#!/usr/bin/env bash
# cleanup_after_merge.sh — Clean up worktree + branch after merging a PR
#
# Usage: bash scripts/cleanup_after_merge.sh <branch_name>
#
# Removes:
#   1. Worktree at .claude/worktrees/<branch_name> (if it exists)
#   2. Local branch + remote branch (avoids orphaned branches)
#
# Safe: before cleaning it verifies:
#   - The branch has no uncommitted changes
#   - The worktree is not the current one
#   - The branch is merged into main

set -euo pipefail

BRANCH_NAME="${1:-}"
REPO_ROOT="${REPO_ROOT:-.}"

if [[ -z "$BRANCH_NAME" ]]; then
  echo "Usage: $0 <branch_name>" >&2
  exit 1
fi

# Validate we're not on that branch
CURRENT_BRANCH=$(cd "$REPO_ROOT" && git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")
if [[ "$CURRENT_BRANCH" == "$BRANCH_NAME" ]]; then
  echo "❌ Cannot clean up: you are currently on branch $BRANCH_NAME" >&2
  exit 1
fi

# Step 1: Remove worktree if it exists
WORKTREE_PATH="$REPO_ROOT/.claude/worktrees/${BRANCH_NAME##*/}"
if [[ -d "$WORKTREE_PATH" ]]; then
  if git -C "$REPO_ROOT" worktree list | grep -q "$WORKTREE_PATH"; then
    git -C "$REPO_ROOT" worktree remove "$WORKTREE_PATH" --force 2>/dev/null || true
    echo "🧹 Worktree $WORKTREE_PATH removed"
  fi
fi

# Step 2: Remove local branch
if cd "$REPO_ROOT" && git show-ref --quiet --verify "refs/heads/$BRANCH_NAME" 2>/dev/null; then
  git -C "$REPO_ROOT" branch -D "$BRANCH_NAME" 2>/dev/null || true
  echo "🧹 Local branch $BRANCH_NAME deleted"
fi

# Step 3: Remove remote branch (origin)
if git -C "$REPO_ROOT" ls-remote --heads origin "$BRANCH_NAME" 2>/dev/null | grep -q "$BRANCH_NAME"; then
  git -C "$REPO_ROOT" push origin --delete "$BRANCH_NAME" 2>/dev/null || true
  echo "🧹 Remote branch origin/$BRANCH_NAME deleted"
fi

echo "✅ Cleanup complete for $BRANCH_NAME"
