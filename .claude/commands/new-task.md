Create a new GitHub issue with the correct structure.

Repo: `$REPO` (set this in .claude/settings.json or at session start)
Description received: $ARGUMENTS

## Step 1 — Gather information

If $ARGUMENTS has a description, use it as a base. Ask (or infer from context) what's missing:

- **Title**: short, with phase prefix (e.g., "P6.C.1 — Enable BMW forum scraper")
- **Phase**: P1 / P2 / P3 / P4 / P5 / P6 / P7 / P8 / P9 / E / B / Other
- **Role**: backend-dev / frontend-dev / database-dev / test-engineer / code-reviewer / devops / planner / researcher
- **Area**: core / api / scraping / frontend / testing / infra / docs
- **Priority**: P0 (critical) / P1 (high) / P2 (medium) / P3 (low)
- **Objective**: what should be accomplished (1-3 sentences)
- **Affected files**: relevant paths
- **Tests**: exact commands to verify
- **Success criteria**: measurable, objective condition

## Step 2 — Determine initial status

- If depends on another issue/phase not completed → `status:blocked`
- If can be started now → `status:ready`

## Step 3 — Create the issue

```bash
gh issue create --repo $REPO \
  --title "<TITLE>" \
  --body "## Objective
<OBJECTIVE>

## Affected files
<FILES>

## Tests
\`\`\`bash
<TESTS>
\`\`\`

## Success criteria
<CRITERIA>" \
  --label "phase:<PHASE>,role:<ROLE>,area:<AREA>,priority:<PRIORITY>,status:<STATUS>"
```

## Step 4 — Add to project and milestone

```bash
# Add to project (get project number from: gh project list --owner <owner>)
gh project item-add <PROJECT_NUM> --owner <OWNER> --url <ISSUE_URL>

# Assign phase milestone (create milestone if needed)
gh issue edit <NUMBER> --repo $REPO \
  --milestone "<PHASE> — <milestone name>"
```

## Step 5 — Confirm

Show the created issue URL and ask if there are related tasks to create.
