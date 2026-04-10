# Skill: `detect_architecture_drift` v1

**Agent:** Architect Agent
**Interface contract:** See `AGENT_SKILLS.md`
**Schedule:** Monthly (configured in `.team/agent-config.yml` under `architect_agent.drift_audit_schedule`)

---

## When This Skill Is Invoked

The Orchestrator invokes this skill on a monthly schedule. It compares active architecture decisions (accepted ADRs) against patterns stored in the `implementation_patterns` memory table to detect drift — cases where the team is building in ways that contradict accepted decisions.

---

## Execution Steps

### Step 1: Load active ADRs

Read `docs/adr/ADR-000-index.md`. Extract all ADRs with status `accepted`. For each accepted ADR, load the Decision and Consequences sections only (not the full text).

### Step 2: Retrieve recent patterns

Call `retrieve_memory` for the `implementation_patterns` table:
- `top_k`: 5
- `global_search`: false
- `project_id`: current project
- Query: "implementation patterns used in the last 90 days"

Also retrieve from `issue_resolution` for any failures in the last 90 days:
- Query: "recurring failures and what went wrong"
- `top_k`: 5

### Step 3: Detect contradictions

For each retrieved `implementation_pattern`, check against each accepted ADR:

| Condition | Classification |
|---|---|
| Pattern explicitly follows the ADR decision | No drift |
| Pattern is silent on the ADR's domain | No drift (insufficient signal) |
| Pattern describes an approach that contradicts the ADR decision | **DRIFT** — flag |
| Pattern references a technology or approach the ADR deprecated | **DRIFT** — flag |

A contradiction exists when the pattern's `when_to_use` or `constraints` field describes behavior that an ADR explicitly prohibits or replaced. Do NOT flag ambiguous cases — only clear contradictions.

### Step 4: Check for superseded decisions

For each accepted ADR, check if a newer ADR with `supersedes: ADR-NNN` exists. If yes, any patterns citing the superseded ADR are stale — flag them for review (not automatic removal).

### Step 5: Produce the drift report

Format the report as a GitHub issue body:

```markdown
## Architecture Drift Report — {YYYY-MM-DD}

**Project:** {project_name}
**Period reviewed:** Last 90 days
**ADRs checked:** {n}
**Patterns checked:** {n}

### Drift Detected

{If none: "No contradictions detected. System appears coherent."}

| ADR | Pattern | Contradiction | Recommendation |
|---|---|---|---|
| ADR-NNN: {title} | {pattern title} | {what contradicts what} | {update pattern / revisit ADR / investigate} |

### Stale Pattern References

Patterns citing superseded ADRs:

| Pattern | Cites | Superseded By | Action |
|---|---|---|---|
| {pattern title} | ADR-NNN | ADR-MMM | Review and update pattern |

### No Action Required

{List patterns that are coherent with their ADRs — brief, for audit record}
```

### Step 6: File the issue

The Orchestrator takes the report and creates a GitHub issue:
- Title: `[Monthly] Architecture Drift Report — {YYYY-MM-DD}`
- Labels: `status:intake`, `arch-audit`, `size:XS`
- Assigned to user for review

The issue is informational only — no agent will auto-fix drift. The user and Architect decide whether to update patterns or revise ADRs.

---

## Hard Stops

Stop and return `status: escalate` if:
- The ADR index is missing or malformed
- More than 5 drift contradictions are detected — this indicates systemic issues beyond a monthly report; escalate immediately rather than deferring to the next cycle
