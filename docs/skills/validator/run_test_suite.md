# Skill: `run_test_suite` v1

**Agent:** Validator Agent
**Interface contract:** See `AGENT_SKILLS.md`

---

## When This Skill Is Invoked

Always the first step of validation. Orchestrator invokes this before `validate_output`. Also invoked standalone for post-merge smoke tests.

---

## Execution Steps

### Step 1: Verify environment

Before running anything:
- Confirm `environment` is `ci` or `staging` — never production
- Confirm the test runner is available (pytest, jest, go test, etc. — check `CLAUDE.md`)
- Confirm required external services are running if `test_type` is `integration` or `e2e`
  - If not running → return `status: error` with reason "Required service {name} is not available in {environment}"
  - Do not attempt to start services — report the gap

### Step 2: Run tests

Execute the appropriate command from `CLAUDE.md`:
- `unit` → `make test-unit` or equivalent
- `integration` → `make test-integration` or equivalent
- `e2e` → `make test-e2e` or equivalent
- `all` → `make test` or equivalent
- If `target_path` is specified → scope the run to that path

Set a hard timeout: 10 minutes for full suite, 5 minutes for smoke tests. If the timeout is hit → return `status: error` with reason "Test suite timed out after {n} seconds."

### Step 3: Collect results

For each test:
- Record: name, file, status (pass/fail/skip), duration
- For failures: capture the full error message and stack trace (truncated to 50 lines per failure)

Compute:
- Total passed / failed / skipped
- Suite duration in seconds
- Coverage percentage (if coverage tooling is configured)
- Coverage delta vs. base branch (if on a PR)

### Step 4: Produce output

Return the structured JSON from `AGENT_SKILLS.md` (`run_test_suite v1` output format).

If `status: error`:
- Include specific reason
- Do not return partial results as if the suite ran successfully
- Orchestrator will route the error to the user

---

## Rules

- Never modify test files to make them pass
- Never skip tests to improve the pass rate — skipped tests count as gaps, not passes
- Never run against production data or endpoints
- If the test command exits with a non-zero code but zero failed tests (e.g., coverage threshold failure) → report as `status: error` with the specific threshold violation
