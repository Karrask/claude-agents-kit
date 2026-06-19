#!/usr/bin/env bash
# validate-issue-sync.sh — Detect and report issues with label/board desync
#
# Usage: bash scripts/validate-issue-sync.sh [--fix]
#
# Checks:
#   - Issues CLOSED but without label status:done
#   - Issues OPEN but with label status:done
#
# With --fix: auto-corrects problematic issues

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FIX_MODE="${1:-}"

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

echo "🔍 Validating issue sync..."
echo "   Repository: $REPO"
echo "   Fix mode: ${FIX_MODE:--}"
echo ""

ISSUES=$(gh issue list --repo "$REPO" --json number,state,labels --limit 200)

PROBLEMS=()
FIXED=0

ISSUE_COUNT=$(echo "$ISSUES" | grep -o '"number"' | wc -l)

for i in $(seq 0 $((ISSUE_COUNT - 1))); do
  ISSUE_NUM=$(echo "$ISSUES" | grep -o '"number": [0-9]*' | sed -n "$((i+1))p" | cut -d' ' -f2)
  [[ -z "$ISSUE_NUM" ]] && continue

  ISSUE_DATA=$(gh issue view "$ISSUE_NUM" --repo "$REPO" --json state,labels 2>/dev/null || echo "{}")
  STATE=$(echo "$ISSUE_DATA" | grep -o '"state": "[^"]*"' | cut -d'"' -f4)
  STATUS_LABEL=$(echo "$ISSUE_DATA" | grep -o '"name": "status:[^"]*"' | head -1 | cut -d'"' -f4)

  # Validation 1: CLOSED without status:done
  if [[ "$STATE" == "CLOSED" && "$STATUS_LABEL" != "status:done" ]]; then
    PROBLEMS+=("#$ISSUE_NUM: CLOSED but has '$STATUS_LABEL' (expected: status:done)")
    if [[ "$FIX_MODE" == "--fix" ]]; then
      bash "$SCRIPT_DIR/gh_issue_transition.sh" "$ISSUE_NUM" done > /dev/null 2>&1
      echo "  ✅ #$ISSUE_NUM: fixed (CLOSED → status:done)"
      FIXED=$((FIXED + 1))
    fi
  fi

  # Validation 2: OPEN with status:done
  if [[ "$STATE" == "OPEN" && "$STATUS_LABEL" == "status:done" ]]; then
    PROBLEMS+=("#$ISSUE_NUM: OPEN but has status:done (inconsistent)")
    if [[ "$FIX_MODE" == "--fix" ]]; then
      gh issue reopen "$ISSUE_NUM" --repo "$REPO" > /dev/null 2>&1
      echo "  ✅ #$ISSUE_NUM: reopened (had status:done but was OPEN)"
      FIXED=$((FIXED + 1))
    fi
  fi
done

if [[ ${#PROBLEMS[@]} -eq 0 ]]; then
  echo "✅ All issues are properly synchronized"
  exit 0
else
  echo "❌ Found ${#PROBLEMS[@]} sync problems:"
  printf '  - %s\n' "${PROBLEMS[@]}"
  echo ""
  if [[ "$FIX_MODE" != "--fix" ]]; then
    echo "💡 To fix: bash scripts/validate-issue-sync.sh --fix"
  else
    echo "✅ Fixed $FIXED issues"
  fi
  exit 1
fi
