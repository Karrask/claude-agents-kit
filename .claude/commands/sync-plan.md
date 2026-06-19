# /sync-plan — Cross-reference master plan ↔ GitHub Issues

Validates alignment between your master plan document and the actual state of GitHub Issues.

## Step 1 — Load configuration

```bash
source .claude/workflow.config 2>/dev/null || true
PLAN_FILE="${PLAN_FILE:-docs/PLAN.md}"
```

If `PLAN_FILE` is not configured or the file doesn't exist, report that sync-plan is not configured and skip gracefully.

## Step 2 — Read the master plan

```bash
cat "$PLAN_FILE"
```

Extract all task/phase references that look like they map to GitHub issues (numbered items, phases, feature names).

## Step 3 — Read open GitHub issues

```bash
gh issue list --repo "$GITHUB_REPO" --json number,title,labels --limit 200 --state open
```

## Step 4 — Read recently closed issues (last 30 days)

```bash
gh issue list --repo "$GITHUB_REPO" --json number,title,labels --limit 100 --state closed \
  | head -100
```

## Step 5 — Cross-reference and report

For each item in the plan:

### ✅ In plan AND has open GitHub issue
```
✅ Phase X.Y — "Description" → Issue #N (status:in-progress)
```

### ⚠️ In plan but NO open issue
```
⚠️  Phase X.Y — "Description" → No issue found (create with /new-task?)
```

### ❓ Issues without clear plan reference
```
❓ Issue #N — "Title" → Not referenced in plan
```

### 📊 Coverage summary
```
Plan items:     XX
Covered:        XX (XX%)
Missing issues: XX
Orphan issues:  XX
```

## Step 6 — Suggested actions

- For missing issues: offer to run `/new-task` for each
- For orphan issues: ask if they should be added to the plan or closed
- If drift is significant: suggest running `/sync-plan` again after reconciling
