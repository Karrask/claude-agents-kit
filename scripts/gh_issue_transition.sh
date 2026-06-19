#!/usr/bin/env bash
# gh_issue_transition.sh — Change issue state in labels AND GitHub Projects v2 board
#
# Usage: bash scripts/gh_issue_transition.sh <issue_number> <status>
#
# Valid statuses:
#   ready        → label status:ready,        board "Todo"
#   in-progress  → label status:in-progress,  board "In Progress"
#   review       → label status:review,        board "Review"
#   blocked      → label status:blocked,       board "Blocked"      (auto-resolves via dependencies)
#   needs-human  → label status:needs-human,   board "Needs Human"  (requires human decision)
#   done         → label status:done,          board "Done"
#
# This script is the ONLY entry point for moving issues between states.
# Calls gh issue edit (labels) + gh_board_status.sh (board) atomically.
# NEVER use `gh issue edit --add-label status:*` directly.

set -euo pipefail

ISSUE_NUMBER="${1:-}"
NEW_STATUS="${2:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Load project config
CONFIG_FILE="$SCRIPT_DIR/../.claude/workflow.config"
if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck source=/dev/null
  source "$CONFIG_FILE"
fi

# Resolve REPO: config → auto-detect from git
REPO="${GITHUB_REPO:-}"
if [[ -z "$REPO" ]]; then
  REPO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner' 2>/dev/null || echo "")
fi
if [[ -z "$REPO" ]]; then
  echo "❌ Could not determine GITHUB_REPO. Set it in .claude/workflow.config" >&2
  exit 1
fi

if [[ -z "$ISSUE_NUMBER" || -z "$NEW_STATUS" ]]; then
  echo "Usage: $0 <issue_number> <ready|in-progress|review|blocked|needs-human|done>" >&2
  exit 1
fi

# All possible status labels
ALL_STATUS_LABELS="status:ready status:in-progress status:review status:blocked status:needs-human status:done"

# Validate target status and map to label
case "$NEW_STATUS" in
  ready)        NEW_LABEL="status:ready" ;;
  in-progress)  NEW_LABEL="status:in-progress" ;;
  review)       NEW_LABEL="status:review" ;;
  blocked)      NEW_LABEL="status:blocked" ;;
  needs-human)  NEW_LABEL="status:needs-human" ;;
  done)         NEW_LABEL="status:done" ;;
  *)
    echo "❌ Unknown status: '$NEW_STATUS'. Valid: ready|in-progress|review|blocked|needs-human|done" >&2
    exit 1
    ;;
esac

# Step 0: Validate consistency (detect desync before transitioning)
ISSUE_STATE=$(gh issue view "$ISSUE_NUMBER" --repo "$REPO" --json state --jq '.state' 2>/dev/null || echo "")
CURRENT_LABELS=$(gh issue view "$ISSUE_NUMBER" --repo "$REPO" --json labels \
  --jq '[.labels[].name | select(startswith("status:"))] | join(",")' 2>/dev/null || echo "")

if [[ "$ISSUE_STATE" == "CLOSED" && "$NEW_STATUS" != "done" ]]; then
  echo "⚠️  Issue #$ISSUE_NUMBER is CLOSED but trying to transition to '$NEW_STATUS'" >&2
  echo "    → If it's done, run: bash scripts/gh_issue_transition.sh $ISSUE_NUMBER done" >&2
  exit 1
fi

# Step 1: Build --remove-label args (only remove existing status labels)
REMOVE_ARGS=()
if [[ -n "$CURRENT_LABELS" ]]; then
  IFS=',' read -ra LABELS_ARR <<< "$CURRENT_LABELS"
  for lbl in "${LABELS_ARR[@]}"; do
    if [[ "$lbl" != "$NEW_LABEL" ]]; then
      REMOVE_ARGS+=(--remove-label "$lbl")
    fi
  done
fi

# Step 2: Update labels
if [[ ${#REMOVE_ARGS[@]} -gt 0 ]]; then
  gh issue edit "$ISSUE_NUMBER" --repo "$REPO" "${REMOVE_ARGS[@]}" --add-label "$NEW_LABEL" > /dev/null
else
  gh issue edit "$ISSUE_NUMBER" --repo "$REPO" --add-label "$NEW_LABEL" > /dev/null
fi
echo "🏷  #$ISSUE_NUMBER labels → $NEW_LABEL"

# Step 3: Update board (Status field in Projects v2)
GITHUB_REPO="$REPO" bash "$SCRIPT_DIR/gh_board_status.sh" "$ISSUE_NUMBER" "$NEW_STATUS"

# Step 4: Open/close issue based on state (done = closed, others = open)
ISSUE_STATE=$(gh issue view "$ISSUE_NUMBER" --repo "$REPO" --json state --jq '.state' 2>/dev/null || echo "")
if [[ "$NEW_STATUS" == "done" ]]; then
  if [[ "$ISSUE_STATE" == "OPEN" ]]; then
    gh issue close "$ISSUE_NUMBER" --repo "$REPO" --reason completed > /dev/null 2>&1 || true
    echo "🔒 #$ISSUE_NUMBER closed (done)"
  fi
elif [[ "$ISSUE_STATE" == "CLOSED" ]]; then
  gh issue reopen "$ISSUE_NUMBER" --repo "$REPO" > /dev/null 2>&1 || true
  echo "🔓 #$ISSUE_NUMBER reopened ($NEW_STATUS)"
fi
