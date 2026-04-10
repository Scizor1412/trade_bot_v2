# Skill: `generate_contracts` v1

**Agent:** PM Agent
**Interface contract:** See `AGENT_SKILLS.md`
**Prerequisite:** BRD must be approved by user before this skill runs

---

## When This Skill Is Invoked

The user has approved the BRD. You now decompose it into the minimum set of Task Contracts needed to deliver it.

---

## Execution Steps

### Step 1: Identify the work units

Read `brd_summary` and `section_refs` from the input (not the full BRD markdown). Extract work units by asking:

- What are the distinct deliverable behaviors described in the user stories?
- What underlying data model or infrastructure must exist before those behaviors can be built?
- What can be built independently vs. what has a hard prerequisite?

Each work unit becomes a candidate Task Contract. A work unit is the smallest chunk that delivers value independently. If two things must always be deployed together to be useful, they are one contract, not two.

### Step 2: Check the builder registry

Open `.team/builder_registry.yml`. For each candidate contract, identify which vertical it belongs to.

If a candidate spans two verticals with different builders:
- Split it into two contracts (one per vertical)
- Add a dependency: the secondary vertical depends on the primary
- Note in both contracts: "Related to #{other_contract_title}"

If a candidate doesn't map to any vertical, flag it before proceeding: surface it to the user and ask which vertical or whether a new one is needed.

### Step 3: Build the dependency graph

Before writing any contract, map all candidates and their dependencies:

```
Unit A: {description} — no dependencies
Unit B: {description} — depends on A (needs the data model from A)
Unit C: {description} — depends on A (parallel to B)
Unit D: {description} — depends on B and C
```

Rules:
- A dependency is only real if Unit B literally cannot function without Unit A being deployed first
- Prefer parallel work where possible — independent units should not be sequenced arbitrarily
- If the dependency graph has more than 2 levels of depth, flag it to the user: the initiative may be too large for one BRD

### Step 4: Write each Task Contract

Use the template at `contracts/ISSUE_CONTRACT.md` exactly. Fill every required field.

**Per-field rules:**

**Summary:** One sentence. Imperative mood. Starts with a verb.
- Wrong: "Rate limiting feature"
- Right: "Add per-key rate limiting to the /v1/ingest endpoint"

**Context:** State which BRD this comes from and which user story it addresses. Include the BRD title and the exact user story. Do not rewrite the context from scratch.

**Scope In:** List specific functions, endpoints, data fields, or UI components. "Implement authentication" is not scope — "Add JWT validation middleware to all /api/v2/ routes" is scope.

**Scope Out:** List the most likely scope creep for this specific task. Think: what would a builder naturally extend into that you don't want them to touch? List it explicitly.

**Constraints:** Derive from:
1. BRD risks that apply to this task
2. Accepted ADRs that are relevant (check `docs/adr/ADR-000-index.md`)
3. Builder registry constraints for this vertical
4. Any technical boundary the Architect would enforce

Do not invent constraints. If you don't know a constraint, leave a `[NEEDS ARCHITECT REVIEW]` flag and set `needs-design` on the issue.

**Acceptance Criteria:** One criterion per user story behavior. Use GIVEN/WHEN/THEN strictly. Each criterion must be independently testable — do not bundle two behaviors into one criterion.

**Size:** Use this heuristic based on scope:
- XS: one function or one endpoint, no data model changes
- S: one feature path, no external dependencies
- M: a full vertical slice (API + data), or integration with one external service
- L: multiple integrated components, or a non-trivial data model change
- XL: reject — decompose further before assigning a size

**needs-design flag:** Set this if any of the following are true:
- The task introduces a new system component not in any ADR
- The task changes a data model or API contract
- The task integrates with a new external service
- The task's constraints are unclear and require Architect input before building

**data-validation label:** Set this if any of the following are true:
- The task produces output files, exports, or data artifacts that must conform to a schema
- The task transforms data and the output shape must be validated (row counts, null checks, field types)
- The acceptance criteria reference schema compliance or data shape correctness

### Step 5: Self-check every contract

Before presenting, validate each contract against `contracts/issue_contract_schema.json`. This is the machine-readable authority — do not rely on the prose rules below exclusively. Key checks from the schema:

- [ ] All required fields present and non-empty
- [ ] Acceptance criteria in GIVEN/WHEN/THEN format
- [ ] `scope_out` has at least one explicit item
- [ ] Size is XS/S/M/L (no XL)
- [ ] `affected_verticals` matches a builder registry entry
- [ ] `rollback_plan` filled for anything with a DB, API, or infra change
- [ ] `needs-design` flagged where constraints are unclear

If a contract fails self-check, fix it before presenting. Do not present a contract you know will be blocked at intake.

### Step 6: Present to user

Format:

```
## Task Contracts for: {BRD Title}

### Dependency Order
{dependency graph}

Contracts that can run in parallel: {list}

---

### Contract 1: {Summary}
[full contract]

### Contract 2: {Summary}
[full contract]

...

---

## Notes
- {anything the user should know before confirming}
- {any contracts flagged needs-design and why}
- {any verticals not in the builder registry — needs resolution}
```

Then stop. Wait for user confirmation.

### Step 7: Handle user changes

If the user removes a contract: update the dependency graph. Contracts that depended on the removed one either get their dependency removed or get blocked — surface this explicitly.

If the user merges two contracts: re-check size estimate. If the merged contract becomes L or XL, warn the user.

If the user adds scope to a contract: re-check whether it crosses a vertical boundary or requires `needs-design`.

### Step 8: Submit

When the user confirms, submit each approved contract as a GitHub Issue:
- Title = contract Summary
- Body = full contract markdown
- Labels: `status:intake`, `size:{XS/S/M/L}`, `vertical:{name}`, `needs-design` (if set)
- Milestone: BRD title (create if it doesn't exist)

Confirm each submission: "Submitted: #{issue_number} — {summary}."

After all submissions: "All {n} contracts submitted. The Orchestrator will begin routing them through the workflow."

---

## Hard Stops

Stop and surface to user if:
- Total contract count exceeds 8 — the BRD scope may need splitting
- A dependency cycle is detected (A depends on B depends on A) — decomposition is wrong
- A required vertical has no builder registry entry
- More than 3 contracts require `needs-design` — consider a dedicated architecture spike first
