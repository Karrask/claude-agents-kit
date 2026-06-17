You are the task orchestrator. Your mission is to find the next ready issue, execute it with the correct subagent, and leave the issue updated.

Repo: `$REPO` (set this in .claude/settings.json or at session start)
Argument received (role or empty): $ARGUMENTS

## Step 1 — Find available tasks

If $ARGUMENTS has a role (e.g., "backend-dev"):
```bash
gh issue list --repo $REPO \
  --label "role:$ARGUMENTS,status:ready" \
  --json number,title,milestone,labels \
  --jq 'sort_by(.milestone.title) | .[:5] | .[] | "#\(.number) [\(.milestone.title // "no phase")] \(.title)"'
```

If $ARGUMENTS is empty, show all ready issues:
```bash
gh issue list --repo $REPO \
  --label "status:ready" \
  --json number,title,milestone,labels \
  --jq '.[:10] | .[] | "#\(.number) \(.labels | map(select(.name | startswith("role:"))) | .[0].name // "?") [\(.milestone.title // "?")] \(.title)"'
```

## Step 2 — Present options and confirm

Show found issues clearly. If the user said "pick for me" or passed exactly one role, take the highest priority automatically (priority:P1 > P2 > P3 > P4).

## Step 3 — Read the complete issue

```bash
gh issue view <NUMBER> --repo $REPO
```

## Step 4 — Mark in-progress (labels + board)

```bash
gh issue edit <NUMBER> --repo $REPO \
  --remove-label "status:ready" \
  --add-label "status:in-progress"

# Sync board column (if using GitHub Projects v2)
bash scripts/gh_board_status.sh <NUMBER> in-progress
```

## Step 5 — Execute with the correct subagent

Determine the subagent based on the issue's `role:*` label:
- `role:backend-dev` → use the **backend-dev** agent
- `role:frontend-dev` → use the **frontend-dev** agent
- `role:database-dev` → use the **database-dev** agent
- `role:test-engineer` → use the **test-engineer** agent
- `role:devops` → use the **devops** agent
- `role:planner` → use the **planner** agent
- `role:researcher` → use the **researcher** agent

Pass the subagent the complete issue context: title, objective, files, tests, and success criteria.

## Step 6 — At completion (subagent handles this, but verify)

```bash
# Mark for review (labels + board)
gh issue edit <NUMBER> --repo $REPO \
  --remove-label "status:in-progress" \
  --add-label "status:review"

bash scripts/gh_board_status.sh <NUMBER> done

# If the PR merges and the issue closes, the board auto-updates to Done.
# If only going to review without closing, keep Done as visual approximation.

# Comment summary
gh issue comment <NUMBER> --repo $REPO \
  --body "## ✅ Completed by subagent

**What was done:** <summary>
**Tests:** PASS / FAIL
**PR:** <url or 'pending'>
**Time:** <approximate>"
```

## Step 7 — Report to user

Inform what issue was worked on, what was done, and what the next logical step would be.
