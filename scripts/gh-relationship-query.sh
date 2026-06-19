#!/usr/bin/env bash
# gh-relationship-query.sh — Query blocking/blocked-by relationships between GitHub issues
#
# Usage:
#   bash scripts/gh-relationship-query.sh 46 --blocked-by      # Issues that block #46
#   bash scripts/gh-relationship-query.sh 46 --blocking        # Issues blocked by #46
#   bash scripts/gh-relationship-query.sh 46 --parent          # Parent issue of #46
#   bash scripts/gh-relationship-query.sh 46 --children        # Sub-issues of #46
#
# Returns: Issue numbers, one per line
# Exit code: 0 if found, 1 if none found

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ISSUE_NUM="${1:-}"
RELATION_TYPE="${2:---blocked-by}"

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

if [[ -z "$ISSUE_NUM" ]]; then
  echo "Usage: $0 <issue_number> [--blocked-by|--blocking|--parent|--children]" >&2
  exit 1
fi

case "$RELATION_TYPE" in
  --blocked-by|--blocking|--parent|--children) ;;
  *)
    echo "Invalid relationship type: $RELATION_TYPE" >&2
    echo "Valid: --blocked-by, --blocking, --parent, --children" >&2
    exit 1
    ;;
esac

QUERY_BLOCKED_BY="
query {
  repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
    issue(number: $ISSUE_NUM) {
      blockedBy(first: 20) {
        edges { node { number } }
      }
    }
  }
}"

QUERY_BLOCKING="
query {
  repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
    issue(number: $ISSUE_NUM) {
      blocking(first: 20) {
        edges { node { number } }
      }
    }
  }
}"

QUERY_PARENT="
query {
  repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
    issue(number: $ISSUE_NUM) {
      parent { number }
    }
  }
}"

QUERY_CHILDREN="
query {
  repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
    issue(number: $ISSUE_NUM) {
      subIssues(first: 20) {
        edges { node { number } }
      }
    }
  }
}"

case "$RELATION_TYPE" in
  --blocked-by) QUERY="$QUERY_BLOCKED_BY" ;;
  --blocking)   QUERY="$QUERY_BLOCKING" ;;
  --parent)     QUERY="$QUERY_PARENT" ;;
  --children)   QUERY="$QUERY_CHILDREN" ;;
esac

RESULT=$(gh api graphql -f query="$QUERY" 2>/dev/null || echo "{}")
NUMBERS=$(echo "$RESULT" | grep -o '"number":[0-9]*' | grep -o '[0-9]*' || echo "")

if [[ -z "$NUMBERS" ]]; then
  exit 1
fi

echo "$NUMBERS"
exit 0
