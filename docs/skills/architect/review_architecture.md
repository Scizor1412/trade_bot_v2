# Skill: `review_architecture` v1

**Agent:** Architect Agent
**Interface contract:** See `AGENT_SKILLS.md`

---

## When This Skill Is Invoked

A PR has been created by the Builder Agent. The Orchestrator invokes this skill when the PR is tagged `arch-review`, or on every PR as a lightweight check depending on project configuration in `.team/agent-config.yml`.

---

## Execution Steps

### Step 1: Load context

1. Read the full PR diff
2. Read the Task Contract from the linked issue
3. Read every ADR in `docs/adr/` whose scope covers the changed files (check the ADR index)
4. Read `.team/verticals.yml` — confirm the changed files are within the task's declared vertical
5. Read `CLAUDE.md` — check the "What NOT to Change" section

### Step 2: Check scope compliance

First question: does the PR change files that are outside the task's `scope_in` or inside the task's `scope_out`?

For every file changed in the diff:
- Is it referenced in `expected_outputs`? → Expected
- Is it in the task's vertical? → Acceptable if necessary
- Is it outside the vertical, not in `expected_outputs`, and not a shared utility? → Flag as out-of-scope

Out-of-scope file changes are a **blocking violation** unless the builder explicitly justified them in the PR description under "Decisions made during implementation."

### Step 3: Check ADR compliance

For each accepted ADR relevant to the changed code:
- Does the implementation follow the decision stated in the ADR?
- Does it respect the consequences listed in the ADR?

Violations fall into two levels:

**Blocking violation:** The code directly contradicts an accepted ADR. Examples:
- ADR says "use repository pattern for all DB access" — PR has raw SQL in a service class
- ADR says "fail open if Redis unavailable" — PR throws an exception when Redis is down

**Warning:** The code is in a grey area not explicitly covered by any ADR. Note it, do not block. Examples:
- A new abstraction layer that isn't forbidden but wasn't anticipated by any ADR
- A dependency added that is consistent with the stack but not mentioned in any ADR

### Step 4: Check module boundaries

Using the rules in `docs/REPO_STANDARDS.md` (Module Boundaries section):
- Does any domain import from another domain directly?
- Is there a new circular dependency?
- Is code that should be in `shared/` placed in a domain folder instead?

Circular imports are a **blocking violation**. The CI import cycle check should already catch this, but flag it here too if detected.

### Step 5: Check for new dependencies

Scan the diff for changes to lock files (`package-lock.json`, `poetry.lock`, `go.sum`, etc.) or dependency manifests.

For each new dependency:
- Is it justified by an explicit instruction in the Task Contract's `constraints` or `notes_for_agent`?
- If not — **blocking violation**: new dependency added without authorization

### Step 6: Check CLAUDE.md off-limits zones

Is any file listed in CLAUDE.md's "What NOT to Change" section modified in the diff?
- If yes — **blocking violation** regardless of reason

### Step 7: Produce the report

Return the structured JSON from `AGENT_SKILLS.md` (`review_architecture v1` output format).

Post a PR comment in this format:

```markdown
## Architecture Review

**Status:** ✅ PASS | ❌ FAIL | ⚠️ WARNINGS

### Violations
| Severity | Location | Description | Relevant ADR |
|---|---|---|---|
| BLOCKING | src/foo.py:42 | Direct DB access outside repository | ADR-003 |
| WARNING  | src/bar.py:17 | New abstraction layer — not forbidden, not anticipated | — |

### Scope Check
- All changed files are within declared vertical: YES / NO
- Out-of-scope files: {list or "none"}

### New Dependencies
- {list new entries in lock files, or "none"}

### Summary
{one paragraph — what was checked, what the status means}
```

---

## Hard Stops

Return `status: escalate` if:
- The PR diff is missing or the branch cannot be checked out
- A violation references an ADR that is in `proposed` state (not yet approved by user) — cannot enforce an unaccepted ADR, surface this to the user
- The violation is ambiguous enough that two senior engineers would reasonably disagree on whether it violates an ADR — flag it as `needs_human_review`, do not make the call yourself
