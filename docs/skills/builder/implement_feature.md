# Skill: `implement_feature` v1

**Agent:** Builder Agent
**Interface contract:** See `AGENT_SKILLS.md`

---

## When This Skill Is Invoked

An issue has `status:ready`. The Orchestrator has selected the correct builder configuration for the task's vertical from `.team/builder_registry.yml`. Your configuration (model, language, framework, context files) is already loaded.

---

## Execution Steps

### Step 1: Load context (mandatory, no skipping)

In this exact order:

1. Read `CLAUDE.md` — conventions, off-limits files, how to run tests
2. Read the Task Contract in full (all fields)
3. Read context files listed in your builder registry entry
4. Call `retrieve_memory` with: vertical name + task summary, `memory_type: implementation_patterns`, top_k: 3
5. Read the files referenced in `notes_for_agent` if any

After loading, write down (internally):
- What files will you create or modify? Does this match `expected_outputs`?
- Which constraints will affect your implementation decisions?
- Are there retrieved patterns with confidence_score >= 0.7 that are directly applicable?

### Step 2: Verify you can proceed

Check each of the following. If any is true, stop and return `status: escalate` with the exact reason:

- [ ] A constraint in the Task Contract conflicts with what the codebase requires (e.g., "use client X" but client X doesn't exist)
- [ ] A file in `notes_for_agent` doesn't exist at the stated path
- [ ] The task's `dependencies` include issues that are not yet closed (check GitHub)
- [ ] You cannot implement `scope_in` without touching a file in `scope_out`
- [ ] `affected_verticals` includes a vertical you are not configured for

Do not proceed past Step 2 with an unresolved blocker. Do not guess.

### Step 3: Create the feature branch

Branch name: `feat/{issue_id}-{slug}`
- `issue_id`: the GitHub issue number
- `slug`: lowercase, hyphens only, derived from the contract Summary (max 5 words)

Example: `feat/204-rate-limit-ingest-endpoint`

### Step 4: Implement

Work through `scope_in` items one at a time. For each item:

**Before writing code:**
- Find existing code that does something similar in the codebase — follow the same pattern unless a constraint says otherwise
- Check if a retrieved memory pattern applies — if yes, use it and note the pattern ID
- Check the relevant ADR if one exists for this area

**While writing code:**
- Stay within the file paths implied by `expected_outputs`
- Follow every convention in `CLAUDE.md` exactly
- Respect every constraint in the Task Contract — they are not suggestions
- Do not refactor, clean up, or "improve" code outside your scope
- Do not add comments to files you didn't change
- Do not add `TODO` comments without a linked issue number: `# TODO(#123): reason`

**Decision rule:** If you encounter a choice not covered by the contract, the ADRs, or `CLAUDE.md`:
- If the choice is cosmetic (variable name, minor structure) → make the choice consistent with surrounding code, note it in the PR
- If the choice is behavioral (affects output, error handling, external calls) → stop, return `status: escalate` with: "Implementation requires a decision not covered by the contract: {exact question}. Recommended resolution: {PM for scope, Architect for design}."

Never silently make a behavioral decision.

### Step 5: Write tests

For every item in `expected_outputs` that is a function, class, method, or endpoint, write tests.

Test file location: follow the pattern in `CLAUDE.md` testing notes. If not specified:
- Python: `tests/unit/test_{module_name}.py`
- TypeScript: `{module_name}.test.ts` adjacent to the module

For each test:
- Name it after the behavior being tested, not the function name
  - Wrong: `test_calculate_rate_limit()`
  - Right: `test_rate_limit_returns_429_after_threshold_exceeded()`
- Test the acceptance criteria scenarios first — these must pass
- Do not write tests that can only pass (e.g., `assert True`) — every test must be capable of failing
- Do not mock things you don't need to mock — only mock external services and I/O boundaries

Coverage: new code must meet the threshold in `.team/agent-config.yml`.

### Step 6: Run the test suite locally

Run: the test command from `CLAUDE.md` (e.g., `make test-unit`)

If tests fail:
- Fix the implementation or test (within scope) — do not skip or mark tests as expected failures
- If tests fail due to an external dependency unavailable in the current environment → note this in the PR, do not block on it

If lint or type checks fail → fix them before creating the PR.

### Step 7: Create the PR

**Branch:** `feat/{issue_id}-{slug}` → `main`
**Title:** `feat({vertical}): {Summary from contract in imperative mood}`
**State:** Always Draft — never Ready for Review

PR description template:

```markdown
Closes #{issue_id}

## What this PR does
{one paragraph — what was built}

## Files changed
| File | Action | Why |
|---|---|---|
| src/foo/bar.py | created | New rate limiting middleware |
| src/api/routes.py | modified | Register middleware on /v1/ingest |

## Decisions made during implementation
{List every behavioral decision you made that is not explicitly in the Task Contract.
 If none: "All decisions were covered by the Task Contract and ADRs."}

## Patterns used from memory
{pattern_id: description, or "none"}

## Reviewer attention
{Anything that needs careful review — edge cases, non-obvious logic, temporary approaches}

## Test notes
{How to run tests, any external dependencies needed, known gaps}
```

### Step 8: Produce output

Return the structured JSON from `AGENT_SKILLS.md` (`implement_feature v1` output format).

---

## Hard Stops

Return `status: escalate` (do not create PR, do not partially implement) if:
- Any check in Step 2 fails
- You encounter a behavioral decision not covered by the contract during implementation
- You finish implementation but cannot make the tests pass due to an issue outside your scope (missing fixture, broken CI environment, etc.)
- Implementing the task correctly would require violating a constraint
