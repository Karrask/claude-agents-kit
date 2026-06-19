#!/usr/bin/env bash
# gh_board_status.sh — Sync GitHub Projects v2 board Status field with issue labels
#
# Usage: bash scripts/gh_board_status.sh <issue_number> <status>
#
# Status values: ready|todo | in-progress | review | blocked | needs-human | done
#
# Configuration (any of these sources, in priority order):
#   1. .claude/workflow.config (GITHUB_REPO, GITHUB_PROJECT_NUMBER, GITHUB_PROJECT_ID, GITHUB_FIELD_ID)
#   2. Environment variables (GITHUB_REPO, PROJECT_ID, FIELD_ID)
#   3. CLI flags: --repo owner/name --project-id ID --field-id ID
#
# To find your PROJECT_ID and FIELD_ID:
#   gh project list --owner <owner> --format json | jq '.projects[]'
#   gh api graphql -f query='query($p: ID!) { node(id: $p) { ... on ProjectV2 { fields(first: 20) { nodes { id name } } } } }' \
#     -f p="$PROJECT_ID" --jq '.data.node.fields.nodes[] | select(.name == "Status") | .id'

set -euo pipefail

ISSUE_NUMBER="${1:-}"
STATUS="${2:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Load project config
CONFIG_FILE="$SCRIPT_DIR/../.claude/workflow.config"
if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck source=/dev/null
  source "$CONFIG_FILE"
fi

# Initialize from config or env
REPO="${GITHUB_REPO:-${REPO:-}}"
PROJECT_ID="${GITHUB_PROJECT_ID:-${PROJECT_ID:-}}"
FIELD_ID="${GITHUB_FIELD_ID:-${FIELD_ID:-}}"
PROJECT_NUMBER="${GITHUB_PROJECT_NUMBER:-}"

# Parse optional CLI flags (override config/env)
shift 2 2>/dev/null || true
while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo)           REPO="$2"; shift 2 ;;
    --project-id)     PROJECT_ID="$2"; shift 2 ;;
    --field-id)       FIELD_ID="$2"; shift 2 ;;
    --project-number) PROJECT_NUMBER="$2"; shift 2 ;;
    *)                echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$ISSUE_NUMBER" || -z "$STATUS" ]]; then
  echo "Usage: $0 <issue_number> <status> [--repo owner/name] [--project-id ID] [--field-id ID]" >&2
  exit 1
fi

# Resolve REPO
if [[ -z "$REPO" ]]; then
  REPO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner' 2>/dev/null || echo "")
  if [[ -z "$REPO" ]]; then
    echo "⚠️  REPO not set and could not auto-detect. Set GITHUB_REPO in .claude/workflow.config" >&2
    exit 0
  fi
fi

OWNER="${REPO%%/*}"

# Resolve PROJECT_ID from project number if not set
if [[ -z "$PROJECT_ID" ]]; then
  if [[ -z "$PROJECT_NUMBER" ]]; then
    echo "❌ PROJECT_ID or GITHUB_PROJECT_NUMBER not set." >&2
    echo "   Set GITHUB_PROJECT_NUMBER in .claude/workflow.config" >&2
    exit 1
  fi
  PROJECT_ID=$(gh project list --owner "$OWNER" --format json --limit 50 2>/dev/null \
    | jq -r --argjson n "$PROJECT_NUMBER" '.projects[] | select(.number == $n) | .id' 2>/dev/null || echo "")
  if [[ -z "$PROJECT_ID" ]]; then
    echo "❌ Could not find project #$PROJECT_NUMBER for owner $OWNER" >&2
    exit 1
  fi
fi

# Resolve FIELD_ID dynamically if not set
if [[ -z "$FIELD_ID" ]]; then
  FIELD_ID=$(gh api graphql -f query='
query($p: ID!) {
  node(id: $p) {
    ... on ProjectV2 {
      fields(first: 30) {
        nodes {
          id
          name
        }
      }
    }
  }
}' -f p="$PROJECT_ID" \
    --jq '.data.node.fields.nodes[] | select(.name == "Status") | .id' 2>/dev/null || echo "")
  if [[ -z "$FIELD_ID" ]]; then
    echo "❌ Could not find 'Status' field in project. Check your project has a Status field." >&2
    exit 1
  fi
fi

# Map status slug → board display name
case "$STATUS" in
  ready|todo)    STATUS_DISPLAY="Todo" ;;
  in-progress)   STATUS_DISPLAY="In Progress" ;;
  review)        STATUS_DISPLAY="Review" ;;
  blocked)       STATUS_DISPLAY="Blocked" ;;
  needs-human)   STATUS_DISPLAY="Needs Human" ;;
  done|closed)   STATUS_DISPLAY="Done" ;;
  *)
    echo "❌ Unknown status: '$STATUS'. Valid: ready|in-progress|review|blocked|needs-human|done" >&2
    exit 1
    ;;
esac

# Resolve option ID dynamically by display name
OPTION_ID=$(gh api graphql -f query='
query($p: ID!) {
  node(id: $p) {
    ... on ProjectV2 {
      fields(first: 30) {
        nodes {
          id
          name
          ... on ProjectV2SingleSelectField {
            options {
              id
              name
            }
          }
        }
      }
    }
  }
}' -f p="$PROJECT_ID" \
  --jq ".data.node.fields.nodes[] | select(.name == \"Status\") | .options[] | select(.name == \"$STATUS_DISPLAY\") | .id" 2>/dev/null || echo "")

if [[ -z "$OPTION_ID" ]]; then
  echo "⚠️  Status option '$STATUS_DISPLAY' not found in project board." >&2
  echo "   Available options may differ — check your board's Status field options." >&2
  exit 0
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
  # Issue not in project yet — add it
  ISSUE_NODE_ID=$(gh api "repos/$REPO/issues/$ISSUE_NUMBER" --jq '.node_id' 2>/dev/null || true)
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
