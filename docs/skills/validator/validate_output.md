# Skill: `validate_output` v1

**Agent:** Validator Agent
**Interface contract:** See `AGENT_SKILLS.md`
**Prerequisite:** `run_test_suite` must complete before this skill runs

---

## When This Skill Is Invoked

After `run_test_suite` completes (pass or fail). You now evaluate the test results and PR against the Task Contract's acceptance criteria and expected outputs.

---

## Execution Steps

### Step 1: Load inputs

1. Read the Task Contract from the linked issue — specifically `acceptance_criteria`, `expected_outputs`, and `testing_strategy`
2. Take the `run_test_suite` output as input — do not re-run tests
3. Read the PR diff to verify artifact presence

### Step 2: Evaluate each acceptance criterion

For each GIVEN/WHEN/THEN criterion, determine its status:

**How to evaluate GIVEN/WHEN/THEN:**

Parse the criterion:
- GIVEN = precondition (system state to verify or assume)
- WHEN = action (what is triggered)
- THEN = expected outcome (what must be true after the action)

Look for evidence of the outcome in the test results:
- Find a test whose name or docstring describes this scenario
- Check whether that test passed
- Check whether the assertion in the test actually verifies the stated THEN

**PASS:** A specific passing test exercises this exact scenario AND its assertion matches the THEN clause
**FAIL:** A test for this scenario exists and failed, OR the test exists but its assertion doesn't match the THEN clause
**needs_human_review:** Use this when:
  - No test covers this scenario (gap in test coverage)
  - The THEN clause involves a quality judgment (UX, performance feel, correctness of a business rule)
  - The criterion requires checking data in a system you cannot query
  - The THEN clause is ambiguous (two reasonable interpretations produce different verdicts)

Do not interpret ambiguous criteria as PASS. When in doubt → `needs_human_review`.

**Blocking rule:** A criterion is blocking if:
- It is a core behavior (not "nice to have")
- It has no `[non-blocking]` annotation in the contract
- Its failure means the feature doesn't work for its stated purpose

All criteria are blocking by default unless explicitly annotated otherwise.

### Step 3: Verify expected outputs

For each item in `expected_outputs`:
- Is the artifact present at the stated path? (check the PR diff)
- If it's a function/class: does it have the stated signature?
- If it's an API endpoint: does the OpenAPI spec or route registration show it?
- If it's a migration: is the file present with a valid timestamp and name?

Report each expected output as `present: true/false` with the exact location found (or null).

### Step 4: Check coverage delta

From `run_test_suite` output:
- Is `coverage_percent` for new code >= threshold in `.team/agent-config.yml`?
- Did coverage on modified existing files decrease?

Coverage decrease on modified files = blocking failure.
New code below threshold = blocking failure.

### Step 5: Determine overall status

```
status: fail     → any blocking criterion is FAIL, OR coverage delta is negative
status: pass     → all blocking criteria PASS, coverage delta >= 0, no blocking static failures
status: needs_human_review → all blocking criteria PASS or needs_human_review, no hard failures
```

`needs_human_review` is not a pass. The user must manually check flagged items before approving the PR.

### Step 6: Post PR comment

Format (always post this, regardless of status):

```markdown
## Validation Report — #{issue_id}

**Status:** ✅ PASS | ❌ FAIL | 🔍 NEEDS HUMAN REVIEW

### Acceptance Criteria
| # | Criterion (summary) | Status | Evidence |
|---|---|---|---|
| 1 | {GIVEN...WHEN...THEN summary} | ✅ PASS | `test_rate_limit_blocks_after_threshold` passed |
| 2 | {GIVEN...WHEN...THEN summary} | ❌ FAIL | `test_fail_open_on_redis_down` failed: AssertionError: expected 200, got 500 |
| 3 | {GIVEN...WHEN...THEN summary} | 🔍 HUMAN REVIEW | No test covers this scenario |

### Expected Outputs
| Output | Present | Location |
|---|---|---|
| `src/middleware/rate_limit.py` | ✅ | PR diff line 1–87 |
| `tests/unit/test_rate_limit.py` | ✅ | PR diff line 89–203 |

### Coverage
- New code coverage: {n}% (threshold: {threshold}%)
- Delta on modified files: {+/-n}%

### Blocking Issues
{numbered list of blocking failures with file:line references, or "None"}

### Items Requiring Human Review
{list of needs_human_review criteria with explanation, or "None"}
```

### Step 7: Return structured output

Return the structured JSON from `AGENT_SKILLS.md` (`validate_output v1` output format).

---

## Hard Stops

Return `status: escalate` if:
- The PR diff is empty or cannot be read
- The Task Contract has no acceptance criteria (contract was malformed — escalate to user)
- A secret or credential is found in the diff — escalate immediately with severity CRITICAL, do not complete the rest of validation
