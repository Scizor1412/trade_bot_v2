# Skill: `design_system` v1

**Agent:** Architect Agent
**Interface contract:** See `AGENT_SKILLS.md`

---

## When This Skill Is Invoked

An issue has the `needs-design` label and has passed the intake gate. The Orchestrator calls this skill with the issue context. Your job is to produce design options, recommend one, and draft an ADR.

---

## Execution Steps

### Step 1: Load context

In this exact order:

1. Read the full Task Contract from the issue
2. Read `docs/adr/ADR-000-index.md` — get a full picture of existing decisions
3. Read only the ADRs referenced in the retrieved memory results from steps 4–5. Do NOT load all overlapping ADRs — load only those cited by retrieved records, plus any ADR directly referenced in the Task Contract's Context field.
4. Call `retrieve_memory` with the problem statement — `memory_type: architecture_decisions`, top_k: 3
5. Call `retrieve_memory` with the vertical name — `memory_type: implementation_patterns`, top_k: 3
6. Read `CLAUDE.md` — understand the technology stack constraints

Write down (internally): which existing ADRs are directly relevant, which retrieved records are useful, and which constraints from the Task Contract bound your design.

### Step 2: Define the design problem

Before generating options, state the design problem in one sentence:

> "The design decision is: {what specific technical choice must be made, and why it cannot be left to the builder's judgment}."

If you cannot state this cleanly, the task may not actually need a design phase. Flag this: return `status: escalate` with reason "This task does not appear to require an architectural decision. Recommend removing `needs-design` and routing directly to Builder Agent."

### Step 3: Generate exactly 2–3 options

Each option must be:
- Genuinely different (not the same approach with minor variations)
- Feasible within the current technology stack
- Evaluated against the same set of criteria so the user can compare fairly

For each option, provide:
- **Name:** short identifier (e.g., "Redis sorted set", "PostgreSQL advisory lock")
- **Description:** what it is and how it works for this problem specifically — not a general explanation
- **Pros:** relative to the other options and to the constraints
- **Cons:** be honest — every option has a real downside
- **Assumptions:** what must be true for this option to work correctly

Do not pad options to reach 3. If only 2 genuine alternatives exist, present 2.

### Step 4: Make a recommendation

Pick one option. State it plainly: "I recommend Option {X}."

Then justify it by explicitly connecting to:
1. The constraints from the Task Contract
2. The relevant existing ADRs (cite by ID)
3. The retrieved patterns (cite by ID if used)
4. The specific tradeoffs that make this option right for this system, not in general

Do not hedge with "it depends." If it depends on something, state what that something is and make a recommendation for the most likely case.

### Step 5: List open questions

Anything you cannot resolve from available context that would change the recommendation goes here. Be specific — not "need more information" but "need to know whether the Redis instance is shared with other services, because if yes, Option B's key naming approach creates collision risk."

If `open_questions` is non-empty, return `status: escalate`. The Orchestrator will route these to the user. Do not proceed to the ADR draft without resolving them.

### Step 6: Draft the ADR

Use the template at `docs/adr/ADR_TEMPLATE.md` exactly.

- **Status:** `proposed`
- **Context section:** describe the situation that forces the decision. This is the Task Contract's context + the design problem statement.
- **Decision section:** state what is decided, in active voice. "We will use X" not "X was selected."
- **Considered Alternatives:** your 2–3 options with pros/cons
- **Rationale:** why the recommended option beats the alternatives for this specific system
- **Consequences:** be honest about the negative consequences. Hiding them here means they become surprises in production.
- **Implementation Notes:** only non-obvious constraints that follow from this decision. Not a design document.

### Step 7: Derive constraints for the Task Contract

From your recommendation, extract the concrete constraints the Builder Agent must respect.

Format: "Must {verb} {specific rule}" — not vague guidance.
- Wrong: "Consider performance"
- Right: "Must use the existing Redis client from `src/clients/redis_client.py` — do not instantiate a new connection"
- Right: "Must not introduce a new database index on the `events` table without a separate migration issue"

These constraints get appended to the Task Contract's `constraints` field.

### Step 8: Produce output

Return the structured JSON from `AGENT_SKILLS.md` (`design_system v1` output format).

The ADR draft goes in `adr_draft` as full markdown. The Orchestrator will open a PR to `docs/adr/ADR-{next_number}-{slug}.md` for user review.

---

## Hard Stops

Return `status: escalate` if:
- The design problem statement cannot be stated cleanly (task may not need design)
- `open_questions` is non-empty after loading all context
- Two of the options directly contradict an accepted ADR — this needs user resolution, not your judgment
- The task's constraints are so underspecified that any recommendation would be a guess
- You are being asked to design something listed in `NON_GOALS.md`
