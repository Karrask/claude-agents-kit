#!/usr/bin/env bash
# gh-dependency-migrate.sh — Migrate text dependencies to GitHub native relationships
#
# Reads a CSV file of dependencies and creates GitHub native blocking relationships
# using gh-relationship-set.sh
#
# Usage:
#   bash scripts/gh-dependency-extract.sh > dependencies.csv
#   bash scripts/gh-dependency-migrate.sh dependencies.csv --dry-run
#   bash scripts/gh-dependency-migrate.sh dependencies.csv
#
# CSV format:
#   source_issue,blocking_issue,status,description

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CSV_FILE="${1:-}"
DRY_RUN="${2:---dry-run}"

if [[ -z "$CSV_FILE" ]]; then
  echo "Usage: $0 <dependencies.csv> [--dry-run]" >&2
  exit 1
fi

if [[ ! -f "$CSV_FILE" ]]; then
  echo "❌ File not found: $CSV_FILE" >&2
  exit 1
fi

echo "🔗 Migrating dependencies to GitHub relationships..."
echo "   File: $CSV_FILE"
echo "   Mode: ${DRY_RUN:---live}"
echo ""

AUDIT_LOG="dependency-migration-$(date +%Y%m%d-%H%M%S).log"
SUCCESS=0
FAILED=0
SKIPPED=0

while IFS=',' read -r SOURCE BLOCKING STATUS DESCRIPTION; do
  [[ "$SOURCE" == "source_issue" ]] && continue

  if [[ -z "$SOURCE" || -z "$BLOCKING" ]]; then
    SKIPPED=$((SKIPPED + 1))
    continue
  fi

  if [[ "$STATUS" != "bloqueante" && "$STATUS" != "blocking" ]]; then
    echo "  ⊘ #$SOURCE → #$BLOCKING ($STATUS) — skipped (not blocking)"
    SKIPPED=$((SKIPPED + 1))
    echo "[SKIP] #$SOURCE → #$BLOCKING ($STATUS)" >> "$AUDIT_LOG"
    continue
  fi

  echo "  → #$SOURCE blocked by #$BLOCKING — $DESCRIPTION"

  if [[ "$DRY_RUN" == "--dry-run" ]]; then
    echo "[DRY-RUN] #$SOURCE blocked-by #$BLOCKING: $DESCRIPTION" >> "$AUDIT_LOG"
    SUCCESS=$((SUCCESS + 1))
  else
    if bash "$SCRIPT_DIR/gh-relationship-set.sh" "$SOURCE" "$BLOCKING" blocked-by > /dev/null 2>&1; then
      echo "    ✅ Created relationship"
      echo "[SUCCESS] #$SOURCE blocked-by #$BLOCKING" >> "$AUDIT_LOG"
      SUCCESS=$((SUCCESS + 1))
    else
      echo "    ❌ Failed to create relationship"
      echo "[ERROR] #$SOURCE blocked-by #$BLOCKING" >> "$AUDIT_LOG"
      FAILED=$((FAILED + 1))
    fi
  fi
done < "$CSV_FILE"

echo ""
echo "📊 Migration Summary:"
echo "   Processed: $((SUCCESS + FAILED + SKIPPED))"
echo "   Success:   $SUCCESS"
echo "   Failed:    $FAILED"
echo "   Skipped:   $SKIPPED"
echo "   Audit log: $AUDIT_LOG"

if [[ "$DRY_RUN" == "--dry-run" ]]; then
  echo ""
  echo "ℹ️  Dry run only. To execute: $0 $CSV_FILE"
  exit 0
fi

[[ $FAILED -gt 0 ]] && { echo "❌ Some migrations failed. Check $AUDIT_LOG"; exit 1; }
echo "✅ Migration complete"
exit 0
