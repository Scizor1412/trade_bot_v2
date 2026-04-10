# Section 7: Validation & Quality Gates

## Overview

Quality gates are enforced at specific checkpoints in the workflow. They are binary: pass or fail. No partial approvals.

There are four gates. Every piece of work passes all four or does not ship.

```
Gate 1: Contract Gate      — before implementation starts
Gate 2: Build Gate         — before PR is reviewed
Gate 3: Review Gate        — before merge
Gate 4: Deployment Gate    — before production
```

---

## Gate 1: Contract Gate

**When:** After issue is created, before `status:ready` is set

**Who enforces:** Orchestrator (automated) + Architect (manual, if design required)

**Checks:**
- [ ] All required Task Contract fields are present and non-empty
- [ ] Acceptance criteria use GIVEN/WHEN/THEN format
- [ ] Size estimate is valid (XS/S/M/L/XL)
- [ ] Rollback plan present if labels include `db-change`, `api-change`, `infra-change`
- [ ] XL-size issues have sub-issues linked
- [ ] If `needs-design`: ADR is committed before status moves to `ready`

**Failure behavior:** Issue moves to `status:blocked`. PM notified with specific missing fields.

---

## Gate 2: Build Gate

**When:** After Builder Agent creates PR, before human review begins

**Who enforces:** Validator Agent (automated)

**Checks run by Validator Agent:**

### 2a. Static Analysis
- Lint: zero errors (warnings logged, not blocking)
- Type check: zero errors
- Import cycle check: no circular imports
- Secret scan: no credentials, tokens, or keys in code

### 2b. Test Suite
- All existing tests pass (no regressions)
- All new tests pass
- Coverage delta >= 0% on changed files
- Coverage on new code >= threshold defined in `.team/agent-config.yml` (default: 80%)

### 2c. Acceptance Criteria Verification
- Each GIVEN/WHEN/THEN criterion evaluated
- Each expected output artifact is present at stated file path
- API contract compliance (if applicable): no breaking changes to existing endpoints

### 2d. Data Validation (only when `data-validation` label is present)
- PM Agent applies `data-validation` label during contract generation when user stories involve data artifacts, output files, or schema-constrained payloads
- Output schemas match declared schemas
- No unexpected nulls in required fields
- Row counts within expected bounds (if declared in contract)

**Failure behavior:**

| Failure type | Action |
|---|---|
| Blocking (type error, failing test, secret found) | PR blocked. `status:qa-hold`. QA notified. |
| Non-blocking (lint warning, coverage slightly below) | PR proceeds with warnings logged. |
| `needs_human_review` criterion | PR proceeds. QA must manually verify criterion. |

**Validator Agent report format:** Structured JSON (see `validate_output` skill definition). Also posted as PR comment in human-readable markdown.

---

## Gate 3: Review Gate

**When:** After Validator Agent passes, before merge

**Who enforces:** Engineer (code review) + QA Engineer (validation sign-off)

**Engineer review checklist:**
- [ ] Code is within scope of the Task Contract
- [ ] Code is explainable — no black-box logic that the reviewer cannot trace
- [ ] No new dependencies added without Architect review (check for new entries in lock file)
- [ ] No ADR violations (can request Architect Agent `review_architecture` skill if uncertain)
- [ ] Tests are meaningful — not just coverage padding
- [ ] No debug code, commented-out code, or TODOs left in (exceptions: `TODO(#issue-number)` with linked issue)

**QA review checklist:**
- [ ] Validator Agent report reviewed
- [ ] All `needs_human_review` criteria manually verified
- [ ] Exploratory testing done for user-facing features
- [ ] Rollback plan is actionable (not just documented)

**Failure behavior:**

| Failure source | Action |
|---|---|
| Engineer requests changes | Specific change added as sub-task. Builder Agent re-invoked for that sub-task. |
| QA holds | `status:qa-hold`. Triage comment added. Escalate to Architect if systemic. |

---

## Gate 4: Deployment Gate

**When:** After merge to main, before deployment to production

**Who enforces:** Validator Agent (smoke tests) + QA Engineer (go/no-go)

**Smoke tests:**
- Defined per-project in `.team/agent-config.yml`
- Must complete in < 5 minutes
- Cover: service starts, health endpoint responds, critical path responds correctly
- Not comprehensive — shallow breadth, not depth

**Failure behavior:**

| Failure | Action |
|---|---|
| Smoke tests fail | Automatic rollback triggered (defined in deploy pipeline). Incident issue created. |
| QA no-go | Deployment paused. Incident review required before retry. |

---

## Test Strategy

### Test Types and Ownership

| Test Type | Written by | Run by | Gate |
|---|---|---|---|
| Unit | Builder Agent + Engineer | Validator Agent | Gate 2 |
| Integration | Builder Agent (basic) + Engineer (complex) | Validator Agent | Gate 2 |
| End-to-end | QA Engineer | Validator Agent | Gate 2 / Gate 4 |
| Smoke | QA Engineer | Validator Agent | Gate 4 |
| Exploratory | QA Engineer | Manual | Gate 3 |
| Data validation | Validator Agent | Validator Agent | Gate 2 |

### Coverage Policy

- New code: >= 80% (configurable per project)
- Existing code: coverage must not decrease on modified files
- Coverage alone is not quality. QA Engineer reviews test quality, not just numbers.
- Generated code (migrations, OpenAPI clients): excluded from coverage requirements

### What Is Not Tested

- External service behavior (mock the boundary, not the behavior)
- Infrastructure (tested via smoke tests, not unit tests)
- Pure configuration (e.g., env var values)

---

## Failure Handling

### Triage Priority

| Severity | Definition | Response time |
|---|---|---|
| P1 | Production incident, data loss, or security issue | Immediate. Rollback first, investigate second. |
| P2 | Gate 4 failure, blocking deployment | Same day. |
| P3 | Gate 2 or Gate 3 failure | Next working session. |
| P4 | Non-blocking warning in Gate 2 | Next sprint planning. |

### Incident Issue Template

When a production failure occurs, Orchestrator auto-creates an incident issue:

```markdown
## Incident

**Severity:** P1 / P2
**Detected at:** {timestamp}
**Triggered by:** deployment of #{pr_number} (issue #{issue_number})

### Symptom
{smoke_test_failure_description}

### Immediate action taken
- [ ] Rollback executed
- [ ] Deployment paused

### Investigation required
<!-- Engineer and QA fill this in -->

### Root cause
<!-- Fill in after resolution -->

### Resolution
<!-- What was done -->

### Prevention
<!-- What process or code change prevents recurrence -->
```

Incident issues use label `incident` + `status:intake` and follow the standard workflow.

---

## Enforcement in CI

All Gate 2 checks run in the CI pipeline defined in `.github/workflows/validate.yml`.

Required CI steps (minimum):
```yaml
steps:
  - lint
  - type-check
  - secret-scan
  - test-unit
  - test-integration
  - coverage-check
  - import-cycle-check
  - validator-agent-report
```

Gates 3 and 4 are enforced via GitHub branch protection rules:
- Required reviewers: 1 Engineer + 1 QA
- Required status checks: all Gate 2 CI steps
- No force pushes to main
- No direct commits to main
