#!/usr/bin/env bash
# gh_board_status.sh — Sync GitHub Projects v2 board Status field with issue labels
# Usage: bash scripts/gh_board_status.sh <issue_number> <status> [--repo owner/repo] [--project-id PROJECT_ID] [--field-id FIELD_ID]
# Status values: todo | in-progress | blocked | done
#
# To find your PROJECT_ID and FIELD_ID:
#   gh project list --owner <owner> --json id,number
#   gh api graphql -f query='query($p: ID!) { node(id: $p) { ... on ProjectV2 { fields(first: 20) { nodes { id name } } } } }' -f p="PROJECT_ID" --jq '.data.node.fields.nodes[] | select(.name == "Status") | .id'

set -euo pipefail

ISSUE_NUMBER="${1:-}"
STATUS="${2:-}"
REPO="${REPO:-}"
PROJECT_ID="${PROJECT_ID:-}"
FIELD_ID="${FIELD_ID:-}"

# Parse optional arguments
while [[ $# -gt 2 ]]; do
  case "$3" in
    --repo)           REPO="$4"; shift 2 ;;
    --project-id)     PROJECT_ID="$4"; shift 2 ;;
    --field-id)       FIELD_ID="$4"; shift 2 ;;
    *)                echo "Unknown option: $3" >&2; exit 1 ;;
  esac
done

# Fallback to environment or prompt
if [[ -z "$PROJECT_ID" ]]; then
  echo "❌ PROJECT_ID not set. Set via env var or --project-id flag"
  echo "   To find your PROJECT_ID: gh project list --owner <owner>"
  exit 1
fi

if [[ -z "$FIELD_ID" ]]; then
  echo "❌ FIELD_ID not set. Set via env var or --field-id flag"
  echo "   To find FIELD_ID: gh api graphql -f query='...' (see script comments)"
  exit 1
fi

# Map status slug → project option ID
# NOTE: These IDs are specific to YOUR GitHub project. You must find them.
# Use: gh api graphql -f query='query($p: ID!) { node(id: $p) { ... on ProjectV2 { fields(first: 20) { nodes { id name options { id name } } } } } }' -f p="$PROJECT_ID" --jq '...'
case "$STATUS" in
  todo|ready)         OPTION_ID="f75ad846" ;;
  in-progress)        OPTION_ID="47fc9ee4" ;;
  blocked)            OPTION_ID="2b93173a" ;;
  done|closed)        OPTION_ID="98236657" ;;
  *)
    echo "❌ Unknown status: '$STATUS'. Use: todo|in-progress|blocked|done" >&2
    exit 1
    ;;
esac

if [[ -z "$ISSUE_NUMBER" ]]; then
  echo "Usage: $0 <issue_number> <todo|in-progress|blocked|done> [--repo owner/repo] [--project-id ID] [--field-id ID]" >&2
  exit 1
fi

# If REPO not set, try to infer from git
if [[ -z "$REPO" ]]; then
  REPO=$(git config --get remote.origin.url 2>/dev/null | sed 's/.*[:/]\([^/]*\)\/\([^/]*\)\.git/\1\/\2/' || echo "")
  if [[ -z "$REPO" ]]; then
    echo "⚠️  REPO not set and could not infer from git origin. Use --repo flag." >&2
    exit 0
  fi
fi

# Step 1: Find the project item ID for this issue
ITEM_ID=$(gh api graphql -f query='
query($project_id: ID!) {
  node(id: $project_id) {
    ... on ProjectV2 {
      items(first: 100) {
        nodes {
          id
          content {
            ... on Issue { number }
          }
        }
      }
    }
  }
}' -f project_id="$PROJECT_ID" \
  --jq ".data.node.items.nodes[] | select(.content.number == $ISSUE_NUMBER) | .id" 2>/dev/null || echo "")

if [[ -z "$ITEM_ID" ]]; then
  # Issue might not be in the project yet — add it
  ISSUE_NODE_ID=$(gh api repos/"$REPO"/issues/"$ISSUE_NUMBER" --jq '.node_id' 2>/dev/null || true)
  if [[ -z "$ISSUE_NODE_ID" ]]; then
    echo "⚠️  Issue #$ISSUE_NUMBER not found in repo $REPO" >&2
    exit 0
  fi
  ITEM_ID=$(gh api graphql -f query='
mutation($project_id: ID!, $content_id: ID!) {
  addProjectV2ItemById(input: { projectId: $project_id, contentId: $content_id }) {
    item { id }
  }
}' -f project_id="$PROJECT_ID" -f content_id="$ISSUE_NODE_ID" \
    --jq '.data.addProjectV2ItemById.item.id' 2>/dev/null || true)
  echo "➕ Added #$ISSUE_NUMBER to project board"
fi

if [[ -z "$ITEM_ID" ]]; then
  echo "⚠️  Could not find or add issue #$ISSUE_NUMBER to project" >&2
  exit 0
fi

# Step 2: Update the Status field
gh api graphql -f query='
mutation($project_id: ID!, $item_id: ID!, $field_id: ID!, $option_id: String!) {
  updateProjectV2ItemFieldValue(input: {
    projectId: $project_id
    itemId: $item_id
    fieldId: $field_id
    value: { singleSelectOptionId: $option_id }
  }) {
    projectV2Item { id }
  }
}' \
  -f project_id="$PROJECT_ID" \
  -f item_id="$ITEM_ID" \
  -f field_id="$FIELD_ID" \
  -f option_id="$OPTION_ID" > /dev/null 2>&1

echo "✅ Board #$ISSUE_NUMBER → $STATUS"
