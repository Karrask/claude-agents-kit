#!/usr/bin/env bash
# validate-branch-state.sh — Pre-commit branch/worktree state validator
# Validates branch and worktree state to prevent common Git mistakes.
# Exit non-zero to block the commit.

set -euo pipefail

REPO_ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
cd "$REPO_ROOT"

ERRORS=()
WARNINGS=()

# ============================================================================
# Check 1: Conflict markers in staged files
# ============================================================================

CONFLICT_FILES=$(git diff --cached --name-only | while read -r f; do
  if [[ -f "$f" ]] && grep -qE "^<<<<<<<|^=======|^>>>>>>>" "$f" 2>/dev/null; then
    echo "$f"
  fi
done)

if [[ -n "$CONFLICT_FILES" ]]; then
  ERRORS+=("Conflict markers found in staged files:")
  while read -r f; do
    ERRORS+=("  - $f")
  done <<< "$CONFLICT_FILES"
  ERRORS+=("")
fi

# ============================================================================
# Check 2: Branch naming convention
# ============================================================================

CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
VALID_BRANCH_PATTERN='^(main|master|develop|staging|feature/[a-zA-Z0-9_-]+|fix/[a-zA-Z0-9_-]+|hotfix/[a-zA-Z0-9_-]+|chore/[a-zA-Z0-9_-]+|refactor/[a-zA-Z0-9_-]+|claude-[a-z]+/[a-zA-Z0-9_-]+)$'

if [[ ! "$CURRENT_BRANCH" =~ $VALID_BRANCH_PATTERN ]]; then
  WARNINGS+=("Branch name '$CURRENT_BRANCH' doesn't match convention.")
  WARNINGS+=("  Recommended patterns: feature/<desc>, fix/<desc>, hotfix/<desc>, chore/<desc>")
fi

# ============================================================================
# Check 3: Working on main with active worktrees
# ============================================================================

WORKTREE_COUNT=$(git worktree list --porcelain | grep -c "^worktree" || echo "0")

if [[ "$CURRENT_BRANCH" == "main" ]] && [[ "$WORKTREE_COUNT" -gt 1 ]]; then
  WARNINGS+=("You are committing to 'main' while $WORKTREE_COUNT worktrees exist.")
  WARNINGS+=("  Consider using a feature branch instead.")
fi

# ============================================================================
# Check 4: Unstaged changes in main (worktree pollution)
# ============================================================================

if [[ "$CURRENT_BRANCH" == "main" ]]; then
  UNSTAGED_COUNT=$(git status --short | grep "^[ MMD]" | wc -l | tr -d ' ')
  if [[ "$UNSTAGED_COUNT" -gt 0 ]]; then
    WARNINGS+=("You have $UNSTAGED_COUNT unstaged change(s) in 'main'.")
    WARNINGS+=("  Consider committing to a feature branch instead.")
  fi
fi

# ============================================================================
# Check 5: Branch tracking consistency
# ============================================================================

for branch in $(git branch --format='%(refname:short)' 2>/dev/null | grep -v "HEAD"); do
  UPSTREAM=$(git config "branch.$branch.remote" 2>/dev/null || true)
  MERGE=$(git config "branch.$branch.merge" 2>/dev/null | sed 's|refs/heads/||' || true)

  if [[ -n "$UPSTREAM" && -n "$MERGE" && "$branch" != "main" && "$branch" != "master" && "$branch" != "develop" ]]; then
    if [[ "$MERGE" == "main" && "$UPSTREAM" != "origin" ]]; then
      : # Branch tracking origin/main is OK for feature branches
    elif [[ "$MERGE" != "main" && "$MERGE" != "$branch" ]]; then
      WARNINGS+=("Branch '$branch' pulls from '$MERGE' but may push elsewhere — check your tracking config")
    fi
  fi
done

# ============================================================================
# Output and exit
# ============================================================================

if [[ ${#ERRORS[@]} -gt 0 ]]; then
  echo ""
  echo "❌ validate-branch-state: ${#ERRORS[@]} error(s) found — commit blocked:"
  for err in "${ERRORS[@]}"; do
    [[ -z "$err" ]] && continue
    echo "   $err"
  done
  echo ""
  echo "Fix the issues above before committing."
  exit 1
fi

if [[ ${#WARNINGS[@]} -gt 0 ]]; then
  echo ""
  echo "⚠️ validate-branch-state: ${#WARNINGS[@]} warning(s):"
  for warn in "${WARNINGS[@]}"; do
    [[ -z "$warn" ]] && continue
    echo "   $warn"
  done
  echo ""
  echo "Commit allowed (warnings only). For better hygiene, address the warnings above."
fi

exit 0
