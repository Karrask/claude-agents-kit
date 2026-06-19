#!/usr/bin/env bash
# unblock-dependent-issues.sh — Auto-unblock issues whose dependencies are done
#
# Uses GitHub native issue relationships (blocked-by via GraphQL API).
# An issue is unblocked only when ALL its blockers have status:done.
#
# Usage:
#   bash scripts/unblock-dependent-issues.sh            # Run and apply
#   bash scripts/unblock-dependent-issues.sh --dry-run  # Preview without changes

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN="${1:-}"

# Load project config
CONFIG_FILE="$SCRIPT_DIR/../.claude/workflow.config"
if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck source=/dev/null
  source "$CONFIG_FILE"
fi

REPO="${GITHUB_REPO:-}"
if [[ -z "$REPO" ]]; then
  REPO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner' 2>/dev/null || echo "")
fi
if [[ -z "$REPO" ]]; then
  echo "❌ Could not determine GITHUB_REPO. Set it in .claude/workflow.config" >&2
  exit 1
fi

echo "🔓 Looking for blocked issues that can be unblocked..."
echo "   Repository: $REPO"
echo "   Method: GitHub native relationships (GraphQL API)"
echo "   Dry run: ${DRY_RUN:--}"
echo ""

BLOCKED_ISSUES=$(gh issue list --repo "$REPO" --label "status:blocked" --json number --limit 200 2>/dev/null \
  | grep -o '"number":[0-9]*' | grep -o '[0-9]*' || true)

if [[ -z "$BLOCKED_ISSUES" ]]; then
  echo "✅ No blocked issues found"
  exit 0
fi

UNBLOCKED=0
STILL_BLOCKED=0

for ISSUE_NUM in $BLOCKED_ISSUES; do
  [[ -z "$ISSUE_NUM" ]] && continue

  BLOCKERS=$(bash "$SCRIPT_DIR/gh-relationship-query.sh" "$ISSUE_NUM" --blocked-by 2>/dev/null || true)

  if [[ -z "$BLOCKERS" ]]; then
    # No native relationships registered — skip (use gh-dependency-migrate.sh to set them up)
    continue
  fi

  ALL_DONE=true
  PENDING_LIST=""

  for BLOCKER in $BLOCKERS; do
    DEP_DATA=$(gh issue view "$BLOCKER" --repo "$REPO" --json labels,state 2>/dev/null || echo "{}")
    DEP_STATUS=$(echo "$DEP_DATA" | grep -o '"name":"status:[^"]*"' | head -1 | sed 's/"name":"//;s/"//')

    if [[ "$DEP_STATUS" != "status:done" ]]; then
      ALL_DONE=false
      PENDING_LIST="$PENDING_LIST #$BLOCKER($DEP_STATUS)"
    fi
  done

  BLOCKER_LIST=$(echo "$BLOCKERS" | tr '\n' ',' | sed 's/,$//')

  if [[ "$ALL_DONE" == "true" ]]; then
    echo "  ✓ #$ISSUE_NUM blocked by [$BLOCKER_LIST] — all ✅ done"

    if [[ "$DRY_RUN" == "--dry-run" ]]; then
      echo "    → [DRY RUN] Would transition to 'ready'"
    else
      bash "$SCRIPT_DIR/gh_issue_transition.sh" "$ISSUE_NUM" ready > /dev/null 2>&1
      echo "    → ✅ Unblocked (#$ISSUE_NUM blocked → ready)"
      UNBLOCKED=$((UNBLOCKED + 1))
    fi
  else
    echo "  ⏳ #$ISSUE_NUM blocked by [$BLOCKER_LIST] — pending:$PENDING_LIST"
    STILL_BLOCKED=$((STILL_BLOCKED + 1))
  fi
done

echo ""
if [[ "$DRY_RUN" == "--dry-run" ]]; then
  echo "📊 [DRY RUN] complete"
else
  echo "📊 Summary:"
  echo "   Unblocked:     $UNBLOCKED"
  echo "   Still blocked: $STILL_BLOCKED"
  [[ $UNBLOCKED -gt 0 ]] && echo "   ✅ Ready for next stage"
fi
