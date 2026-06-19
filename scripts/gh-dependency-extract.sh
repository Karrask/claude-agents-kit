#!/usr/bin/env bash
# gh-dependency-extract.sh — Extract dependency declarations from blocked issues
#
# Outputs a CSV of dependencies found in issue bodies (text-based, not native relationships).
# Use gh-dependency-migrate.sh to convert these to native GitHub relationships.
#
# Usage: bash scripts/gh-dependency-extract.sh > dependencies.csv

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CONFIG_FILE="$SCRIPT_DIR/../.claude/workflow.config"
if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck source=/dev/null
  source "$CONFIG_FILE"
fi

REPO="${GITHUB_REPO:-}"
if [[ -z "$REPO" ]]; then
  REPO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner' 2>/dev/null || echo "")
fi

echo "source_issue,blocking_issue,status,description"

BLOCKED=$(gh issue list --repo "$REPO" --label "status:blocked" --json number --limit 200 2>/dev/null)

echo "$BLOCKED" | grep -o '"number":[0-9]*' | grep -o '[0-9]*' | sort -u | while read -r ISSUE_NUM; do
  TMP=$(mktemp)
  gh issue view "$ISSUE_NUM" --repo "$REPO" > "$TMP" 2>/dev/null || { rm -f "$TMP"; continue; }

  DEPS=$(grep -A 15 "## Dependencias\|## Dependencies\|Bloqueado por\|Blocked by" "$TMP" | grep "^- #" || true)
  rm -f "$TMP"

  [[ -z "$DEPS" ]] && continue

  while IFS= read -r line; do
    BLOCKING=$(echo "$line" | sed 's/^- #\([0-9]*\).*/\1/')
    STATUS="bloqueante"
    [[ "$line" =~ "recomendado" ]] && STATUS="recomendado"
    [[ "$line" =~ "opcional" ]] && STATUS="opcional"
    DESC=$(echo "$line" | sed 's/^- #[0-9]* \(.*\) —.*/\1/' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    echo "$ISSUE_NUM,$BLOCKING,$STATUS,$DESC"
  done <<< "$DEPS"
done
