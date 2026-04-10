# Skill: `orchestrate_task` v1

**Agent:** Orchestrator
**Interface contract:** See `AGENT_SKILLS.md`

---

## When This Skill Is Invoked

On every GitHub issue or PR event: label change, PR creation, PR merge, PR comment from an agent. This is the Orchestrator's core loop.

---

## Execution Steps

### Step 1: Read current state

1. Read the current issue labels — identify the `status:*` label
2. Read the last agent output attached to the issue (stored as a GitHub comment with marker `<!-- orchestrator-state -->`)
3. Read `workflow/ORCHESTRATOR_RULES.md` — do this on every invocation, not from cache

### Step 1a: Proactive memory pre-fetch (status:intake only)

When the issue is in `status:intake` and the contract is complete, pre-fetch memory before routing:

1. Extract tags and vertical from the issue labels
2. Call `retrieve_memory` with the problem statement:
   - `memory_type`: based on issue labels — `architecture_decisions` if `needs-design`, otherwise `implementation_patterns`
   - `top_k`: 3
   - `project_id`: current project
3. Append all returned `structured_summary` results to the issue body under a new `## Agent Context` section using this format:

```markdown
## Agent Context
<!-- pre-fetched by Orchestrator at intake -->
| # | Pattern | When to Use | Constraints |
|---|---|---|---|
| 1 | {pattern} | {when_to_use} | {constraints} |
```

4. Agents read this section instead of querying memory themselves on common tasks. This eliminates redundant retrieval calls.

Skip this step if `## Agent Context` is already present in the issue body (already pre-fetched).

### Step 2: Validate the current state

Is the current `status:*` label a valid state in the state machine?
- If no (human changed it to an invalid state): revert the label, post a comment explaining the revert, notify the user, stop
- If yes: continue

### Step 3: Determine the next action

Use the routing rules from `ORCHESTRATOR_RULES.md`. Map current status to the next action.

**Contract completeness check (status:intake only):**
Read the issue body. Validate against `contracts/issue_contract_schema.json` (machine-readable schema — this is authoritative). Also verify:
- `affected_verticals` has a matching entry in `.team/builder_registry.yml`
- Acceptance criteria match GIVEN/WHEN/THEN format
- If `db-change`, `api-change`, or `infra-change` label is present: rollback plan exists

If the contract is incomplete → `status:blocked`, post comment listing exactly which fields fail, notify user. Stop.

**Builder selection (status:ready only):**
Read `affected_verticals` from the contract.
Look up the vertical in `.team/builder_registry.yml`.
- Not found → `status:blocked`, notify user: "No builder registered for vertical: {name}. Add an entry to `.team/builder_registry.yml` before proceeding."
- Multiple verticals mapping to different builders → `status:blocked`, notify user: "Task spans multiple verticals with different builders. Recommend decomposition."
- Single match found → use that builder configuration

**Escalation check (any status):**
If the last agent output is `status: escalate`:
- Do NOT re-invoke the same agent
- Route to the correct human based on `route_escalation` skill
- Set `status:blocked`
- Stop

**Retry check (any status):**
Read the `<!-- orchestrator-state -->` comment from the issue and extract `retry.{current_step}`:
- Count < 3 → proceed with invocation, increment counter
- Count >= 3 → `status:blocked`, notify user with full context, stop all agent invocations

### Step 4: Token budget check

Before invoking any agent skill, estimate the input payload token count using the 4 chars/token ratio for text, 3 chars/token for code. Compare against the `max_input_tokens` limit for the target skill in `AGENT_SKILLS.md`.

If over limit, apply the trimming sequence (defined in `AGENT_SKILLS.md` → Token Budget Enforcement) in order until the payload is within budget. If the payload cannot be reduced below the limit after all trimming steps, set `status:blocked` and notify user — do not invoke the agent.

### Step 5: Execute the next action

Based on the routing rules, do one of:

**invoke_agent:** call the correct agent skill with the correct input. Update the `<!-- orchestrator-state -->` comment on the issue with the new execution state. Transition issue to the next status label.

**notify_human:** post a GitHub comment tagging the user. Set `status:blocked` if waiting for response. Include:
  - What is needed
  - Which agent or step is waiting
  - What the user needs to do to unblock

**block:** set `status:blocked`, post reason as a comment. Do not invoke any agent.

**complete:** set `status:done`. Trigger `store_learning` asynchronously. Close the issue.

### Step 6: Update state

- Apply the new `status:*` label (remove the old one first)
- Update the `<!-- orchestrator-state -->` comment on the issue: write the agent invocation result, new retry count, and SLA timestamp for the new status

### Step 7: SLA check

After applying the new state, check SLA for the issue:
- Compute time-in-current-state from the label application timestamp
- Compare to the SLA for this status from `.team/sla.yml` using the issue's size estimate
- If at 80% → notify user with: "Issue #{id} has been in {status} for {time}. SLA threshold is {limit}."
- If at 100% → notify user + log escalation
- If at 150% → `status:blocked`, notify user, stop routing

### Step 8: Produce output

Return the structured JSON from `AGENT_SKILLS.md` (`orchestrate_task v1` output format).

---

## Hard Stops

Do not invoke any agent if:
- Retry count for current step is >= 3
- Last agent output is `status: escalate` and it hasn't been resolved by the user
- The issue is in `status:blocked`
- The builder registry has no entry for the required vertical
- The state transition would skip a state in the machine
