#!/usr/bin/env bash
# gh-dependency-extract-all.sh — Extract ALL dependency declarations from all issues
#
# Comprehensive version: scans all issues (not just blocked ones).
# Outputs CSV suitable for gh-dependency-migrate.sh.
#
# Usage: bash scripts/gh-dependency-extract-all.sh > dependencies.csv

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

TMP=$(mktemp)
trap "rm -f $TMP" EXIT

echo "source_issue,blocking_issue,status,source_format"

gh issue list --repo "$REPO" --json number --limit 500 2>/dev/null | \
  grep -o '"number":[0-9]*' | grep -o '[0-9]*' | sort -u | while read -r ISSUE_NUM; do

  [[ -z "$ISSUE_NUM" ]] && continue

  gh issue view "$ISSUE_NUM" --repo "$REPO" 2>/dev/null > "$TMP" || continue
  [[ ! -s "$TMP" ]] && continue

  # Extract (#XX) — bloqueante/blocking patterns
  grep -oE '\(#[0-9]+\)[^—]*— (bloqueante|blocking|recomendado)' "$TMP" | \
    sed "s/.*(\(#[0-9]*\)).* — \(bloqueante\|blocking\|recomendado\)/\1,\2/;s/#//" | \
    while read -r match; do
      [[ -n "$match" ]] && echo "$ISSUE_NUM,$match,inline-parens"
    done

  # Extract "- #XX" list patterns
  grep '^- #' "$TMP" | while read -r line; do
    BLOCKING=$(echo "$line" | sed 's/^- #\([0-9]*\).*/\1/')
    STATUS=$(echo "$line" | grep -o '\(bloqueante\|blocking\|recomendado\)' | head -1 || echo "bloqueante")
    [[ -n "$BLOCKING" ]] && echo "$ISSUE_NUM,$BLOCKING,$STATUS,dash-list"
  done
done
