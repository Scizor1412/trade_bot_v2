# Skill: `route_escalation` v1

**Agent:** Orchestrator
**Interface contract:** See `AGENT_SKILLS.md`

---

## When This Skill Is Invoked

An agent has returned `status: escalate`. The Orchestrator must route the escalation to the correct person (always the user, but with the right context and framing) and block further execution until resolved.

---

## Execution Steps

### Step 1: Parse the escalation

Read the agent's escalation output:
- `reason`: what caused the escalation
- `blocking_question` or `blocking_decision`: the specific thing that needs resolution

Classify the escalation type:

| Escalation content | Type | Who resolves |
|---|---|---|
| "Should X be included in scope?" | scope | User (PM decision) |
| "Which design approach is correct?" | design | User (Architect decision) |
| "Dependency #{n} is not yet done" | dependency | User (sequencing decision) |
| "Constraint conflicts with codebase" | design | User (Architect decision) |
| "CLAUDE.md is missing or incomplete" | configuration | User (setup required) |
| "No builder registered for vertical" | configuration | User (registry setup required) |
| "Secret or credential detected" | security | User (immediate) — severity CRITICAL |
| "Task not testable in environment" | environment | User (infra decision) |

### Step 2: Compose the notification

Write a GitHub issue comment that contains:

1. **Which agent escalated** and at which step
2. **The exact question or blocker** — copy from the agent's output, do not paraphrase
3. **Why it can't be resolved automatically** — one sentence
4. **What the user needs to do** — specific, actionable
5. **What happens after the user responds** — so the user knows the workflow will resume

Format:

```markdown
## Escalation — {agent name} requires input

**Step blocked:** {e.g., "Implementation — feat/204-rate-limit"}
**Type:** {scope | design | dependency | configuration | security | environment}

### Blocking question
{exact question from agent output}

### Why this can't be auto-resolved
{one sentence}

### What to do
{specific action — e.g., "Reply to this comment with your decision" or "Add a builder registry entry for vertical X" or "Close issue #198 first"}

### After you respond
{e.g., "The Orchestrator will re-invoke the Builder Agent with your answer appended to the contract."}
```

For **security** escalations (secret detected):
- Use CRITICAL severity in the comment
- Tag the user explicitly
- Do not include the secret value
- Add: "No further validation or review should occur on this PR until this is resolved."

### Step 3: Set issue state

- Set `status:blocked`
- Update the `<!-- orchestrator-state -->` comment on the issue with escalation details (type, timestamp, blocking_question)
- Record the escalation type and timestamp for audit log

### Step 4: Wait

Do not re-invoke the escalating agent until the user explicitly responds.

When the user responds:
- If the response resolves the blocking question: append the resolution to the Task Contract's `notes_for_agent` or `constraints` field (whichever is appropriate), remove `status:blocked`, reset the retry counter for this step, re-invoke the agent
- If the response raises a new question: treat as a new escalation, repeat this skill
- If the user says "discard this task": close the issue with reason, do not store learning

---

## Rules

- Every escalation reaches the user. There is no silent discarding of escalations.
- Escalation context is never summarized or paraphrased — copy the agent's exact question
- The retry counter is NOT incremented for escalations — an escalation is not a failure, it's a stop for input
- An escalation resolved by the user resets the step's retry counter to 0
