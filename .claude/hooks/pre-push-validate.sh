#!/usr/bin/env bash
# pre-push-validate.sh — Pre-push validation for branch state
# Runs before 'git push' to catch issues before they reach remote.
# Exit non-zero to block the push.

set -euo pipefail

REPO_ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$REPO_ROOT"

ERRORS=()
WARNINGS=()

# ============================================================================
# Check 1: Verify remote is not ahead of local (would cause non-ff push)
# ============================================================================

REMOTE_BRANCH=$(git rev-parse --abbrev-ref --symbolic-full-name @{u} 2>/dev/null | sed 's|origin/||' || true)
if [[ -n "$REMOTE_BRANCH" ]]; then
  LOCAL_AHEAD=$(git rev-list --count "$REMOTE_BRANCH..HEAD" 2>/dev/null || echo "0")
  REMOTE_AHEAD=$(git rev-list --count "HEAD..$REMOTE_BRANCH" 2>/dev/null || echo "0")

  if [[ "$REMOTE_AHEAD" -gt 0 && "$LOCAL_AHEAD" -eq 0 ]]; then
    ERRORS+=("Remote '$REMOTE_BRANCH' has commits you don't have. Pull first.")
  fi
  if [[ "$REMOTE_AHEAD" -gt 0 && "$LOCAL_AHEAD" -gt 0 ]]; then
    ERRORS+=("Both local and remote have diverged. Merge or rebase before pushing.")
  fi
fi

# ============================================================================
# Check 2: Warn if pushing directly to main
# ============================================================================

CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
if [[ "$CURRENT_BRANCH" == "main" ]]; then
  WARNINGS+=("You are about to push directly to 'main'. Consider a feature branch.")
fi

# ============================================================================
# Check 3: Verify no excessive untracked files in worktrees (would be orphaned)
# ============================================================================

for wt in $(git worktree list --porcelain | grep "^worktree" | awk '{print $2}'); do
  UNTRACKED=$(git -C "$wt" status --short 2>/dev/null | grep "^??" | wc -l | tr -d ' ')
  if [[ "$UNTRACKED" -gt 10 ]]; then
    WARNINGS+=("Worktree '$wt' has $UNTRACKED untracked files — consider cleaning up")
  fi
done

# ============================================================================
# Check 4: Warn about local branches without upstream that have many commits
# ============================================================================

for branch in $(git branch --format='%(refname:short)' 2>/dev/null | grep -v "main\|HEAD"); do
  UPSTREAM=$(git config "branch.$branch.remote" 2>/dev/null || true)
  if [[ -z "$UPSTREAM" ]]; then
    LOCAL_COMMITS=$(git rev-list --count "$branch" 2>/dev/null || echo "0")
    if [[ "$LOCAL_COMMITS" -gt 5 ]]; then
      WARNINGS+=("Branch '$branch' has no upstream and $LOCAL_COMMITS commits — push to create remote?")
    fi
  fi
done

# ============================================================================
# Check 5: Validate GitHub issue sync (CLOSED/OPEN vs status:* labels)
# ============================================================================

if [[ -f "$REPO_ROOT/scripts/validate-issue-sync.sh" ]]; then
  SYNC_CHECK=$(bash "$REPO_ROOT/scripts/validate-issue-sync.sh" 2>&1 || true)
  if echo "$SYNC_CHECK" | grep -qE "❌ Found|❌ Encontrados"; then
    echo "⚠️  Issue sync problems detected — auto-fixing..."
    bash "$REPO_ROOT/scripts/validate-issue-sync.sh" --fix > /dev/null 2>&1 || true
    SYNC_CHECK=$(bash "$REPO_ROOT/scripts/validate-issue-sync.sh" 2>&1 || true)

    if echo "$SYNC_CHECK" | grep -qE "❌ Found|❌ Encontrados"; then
      ERRORS+=("GitHub issue desync detected and auto-fix failed.")
      ERRORS+=("Run: bash scripts/validate-issue-sync.sh --fix")
    else
      WARNINGS+=("GitHub issues were auto-synced before push.")
    fi
  fi
fi

# ============================================================================
# Check 6: Auto-unblock issues whose dependencies are done
# ============================================================================

if [[ -f "$REPO_ROOT/scripts/unblock-dependent-issues.sh" ]]; then
  UNBLOCK_OUTPUT=$(bash "$REPO_ROOT/scripts/unblock-dependent-issues.sh" 2>&1 || true)
  if echo "$UNBLOCK_OUTPUT" | grep -q "Unblocked:\|Desbloqueados:"; then
    WARNINGS+=("GitHub issues were auto-unblocked (dependencies resolved).")
    while IFS= read -r line; do
      [[ "$line" =~ ✅ ]] && WARNINGS+=("  $line")
    done <<< "$UNBLOCK_OUTPUT"
  fi
fi

# ============================================================================
# Output and exit
# ============================================================================

if [[ ${#ERRORS[@]} -gt 0 ]]; then
  echo ""
  echo "❌ pre-push-validate: ${#ERRORS[@]} error(s) — push blocked:"
  for err in "${ERRORS[@]}"; do
    [[ -z "$err" ]] && continue
    echo "   $err"
  done
  echo ""
  exit 1
fi

if [[ ${#WARNINGS[@]} -gt 0 ]]; then
  echo ""
  echo "⚠️  pre-push-validate: ${#WARNINGS[@]} warning(s):"
  for warn in "${WARNINGS[@]}"; do
    [[ -z "$warn" ]] && continue
    echo "   $warn"
  done
  echo ""
  echo "Push allowed (warnings only)."
fi

exit 0
