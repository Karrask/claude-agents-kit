#!/usr/bin/env bash
# sync-agents-docs.sh — Manual wrapper for AGENTS.md synchronization
#
# AGENTS.md is auto-generated from CLAUDE.md (single source of truth).
# This script triggers that sync manually.
#
# Usage:
#   bash scripts/sync-agents-docs.sh           # Show status and apply sync
#   bash scripts/sync-agents-docs.sh --check   # Check only (no changes)
#   bash scripts/sync-agents-docs.sh --force   # Force sync (overrides manual edits)
#
# Auto-sync also runs after every git commit via .claude/hooks/sync-agents.sh

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

bash .claude/hooks/sync-agents.sh "${@:-}"
