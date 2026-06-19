#!/usr/bin/env bash
# gh-relationship-set.sh — Set blocking/blocked-by relationships between GitHub issues
#
# Usage:
#   bash scripts/gh-relationship-set.sh 46 35 blocked-by   # Mark #46 as blocked by #35
#   bash scripts/gh-relationship-set.sh 46 35 blocking     # Mark #46 as blocking #35
#   bash scripts/gh-relationship-set.sh 46 35 parent       # Set #35 as parent of #46
#
# Exit code: 0 on success, 1 on error

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ISSUE_NUM="${1:-}"
TARGET_NUM="${2:-}"
RELATION_TYPE="${3:-blocked-by}"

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

OWNER="${REPO%%/*}"
REPO_NAME="${REPO##*/}"

if [[ -z "$ISSUE_NUM" || -z "$TARGET_NUM" ]]; then
  echo "Usage: $0 <issue_number> <target_number> [blocked-by|blocking|parent]" >&2
  exit 1
fi

case "$RELATION_TYPE" in
  blocked-by|blocking|parent) ;;
  *)
    echo "Invalid relationship type: $RELATION_TYPE" >&2
    echo "Valid: blocked-by, blocking, parent" >&2
    exit 1
    ;;
esac

echo "🔗 Setting relationship: #$ISSUE_NUM → $RELATION_TYPE → #$TARGET_NUM"

# Fetch GraphQL node IDs for both issues
QUERY_IDS="
query {
  repo1: repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
    issue1: issue(number: $ISSUE_NUM) { id number }
  }
  repo2: repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
    issue2: issue(number: $TARGET_NUM) { id number }
  }
}"

ID_RESULT=$(gh api graphql -f query="$QUERY_IDS" 2>/dev/null || echo "{}")
ISSUE_ID=$(echo "$ID_RESULT" | grep -o '"id":"I_[^"]*"' | head -1 | sed 's/"id":"\([^"]*\)"/\1/' || echo "")
TARGET_ID=$(echo "$ID_RESULT" | grep -o '"id":"I_[^"]*"' | tail -1 | sed 's/"id":"\([^"]*\)"/\1/' || echo "")

if [[ -z "$ISSUE_ID" || -z "$TARGET_ID" ]]; then
  echo "❌ Could not get GraphQL IDs for #$ISSUE_NUM or #$TARGET_NUM" >&2
  echo "   Verify the issues exist and you have access" >&2
  exit 1
fi

echo "   Issue #$ISSUE_NUM: $ISSUE_ID"
echo "   Target #$TARGET_NUM: $TARGET_ID"

case "$RELATION_TYPE" in
  blocked-by)
    MUTATION="mutation { addBlockedBy(input: {issueId: \"$ISSUE_ID\", blockingIssueId: \"$TARGET_ID\"}) { issue { number } } }"
    ;;
  blocking)
    MUTATION="mutation { addBlockedBy(input: {issueId: \"$TARGET_ID\", blockingIssueId: \"$ISSUE_ID\"}) { issue { number } } }"
    ;;
  parent)
    MUTATION="mutation { addSubIssue(input: {issueId: \"$TARGET_ID\", subIssueId: \"$ISSUE_ID\"}) { issue { number } } }"
    ;;
esac

RESULT=$(gh api graphql -f query="$MUTATION" 2>/dev/null || echo "{}")

if echo "$RESULT" | grep -q '"errors"'; then
  echo "❌ Error setting relationship:" >&2
  echo "$RESULT" | grep '"message"' | head -1 >&2
  exit 1
fi

echo "✅ Relationship set successfully"
exit 0
