You are the daily project orchestrator. Your mission is to analyze the current project state and launch the appropriate agents autonomously.

Repo: `$REPO` (set this in .claude/settings.json or at session start)
Parallel slots limit: 3 agents simultaneously (don't launch more if ≥3 are in status:in-progress)

---

## Step 1 — Read current state

```bash
# Issues in progress (occupied slots)
gh issue list --repo $REPO --label "status:in-progress" \
  --json number,title,labels --template '{{range .}}#{{.number}} {{.title}}{{"\n"}}{{end}}'

# Ready issues sorted by priority (P1 first)
gh issue list --repo $REPO --label "status:ready" --limit 20 \
  --json number,title,milestone,labels \
  --template '{{range .}}#{{.number}} [{{range .labels}}{{if eq .name "priority:P1"}}P1{{else if eq .name "priority:P2"}}P2{{else if eq .name "priority:P3"}}P3{{else if eq .name "priority:P4"}}P4{{end}}{{end}}] [{{range .labels}}{{if hasPrefix .name "role:"}}{{.name}}{{end}}{{end}}] {{.title}}{{"\n"}}{{end}}'

# Recent git activity (last 48h)
git -C . log --oneline --since="2 days ago" --no-merges | head -15
```

## Step 2 — Decide

Using the above information, reason briefly:

1. **Slots available?** If ≥3 are in `status:in-progress`, DO NOT launch more agents. Report status and stop.
2. **Unblockable blockers?** If a `blocked` issue depends on something already done, change to `ready` before launching.
3. **P1/P2 `ready` issues?** Prioritize them. Group by role for efficiency.
4. **Need new tasks?** Only if there's an obvious gap not covered by any open issue.

Maximum: launch (3 - occupied_slots) agents in parallel.

## Step 3 — Launch agents in parallel

For each selected issue:

```bash
# Mark in-progress + sync board
gh issue edit <NUMBER> --repo $REPO \
  --remove-label "status:ready" --add-label "status:in-progress"
bash scripts/gh_board_status.sh <NUMBER> in-progress
```

Then launch agents with Agent tool based on the issue's `role:*` label:
- `role:backend-dev` → **backend-dev** agent
- `role:frontend-dev` → **frontend-dev** agent
- `role:database-dev` → **database-dev** agent
- `role:test-engineer` → **test-engineer** agent
- `role:devops` → **devops** agent
- `role:planner` → **planner** agent
- `role:researcher` → **researcher** agent

## Step 4 — At completion (each agent handles this)

```bash
# Mark for review
gh issue edit <NUMBER> --repo $REPO \
  --remove-label "status:in-progress" --add-label "status:review"

bash scripts/gh_board_status.sh <NUMBER> done

# Comment summary
gh issue comment <NUMBER> --repo $REPO \
  --body "## ✅ Daily-plan completed

**What was done:** <summary>
**Tests:** PASS/FAIL
**PR:** <url>"
```

## Step 5 — Final summary

Report:
- Issues worked on today: #X, #Y, #Z
- Board status updated
- Next session suggested: when and what priority
