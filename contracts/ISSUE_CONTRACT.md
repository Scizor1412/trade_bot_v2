# Section 3: Task Contract Standard

## Purpose

The Task Contract is the single source of truth for any unit of work. It is consumed by agents and humans alike. Incomplete contracts are rejected at the intake gate — no exceptions.

Every GitHub Issue is a Task Contract. There is no informal work.

---

## Task Contract Template

Copy this template exactly. Every field is required unless marked `[optional]`.

```markdown
## Task Contract

### Summary
<!-- One sentence. What needs to be done. Not why, not how. -->


### Context
<!-- Why does this task exist? What problem does it solve?
     Include: relevant system state, prior decisions, dependencies.
     Reference ADRs if applicable: docs/adr/ADR-NNN.md
     Do NOT include implementation ideas here. -->


### Scope

**In scope:**
- <!-- Bullet list. Be specific. "Add X to Y" not "improve Z" -->

**Out of scope:**
- <!-- Explicitly list what is NOT part of this task.
     If something is ambiguous, put it out of scope and create a separate issue. -->


### Constraints
<!-- Technical and non-technical boundaries that MUST be respected.
     Examples:
     - Must not break the existing API contract for /v1/users
     - Must complete within a single database transaction
     - Must not introduce new dependencies without Architect approval
     - Response time must stay under 200ms at p95
     Architect fills this section during design phase if needs-design is set. -->


### Expected Outputs
<!-- Concrete deliverables. Not "working code" — specific artifacts.
     Examples:
     - New function `calculate_risk_score(user_id: str) -> float` in `src/scoring/`
     - Migration file in `db/migrations/`
     - Updated OpenAPI spec in `docs/api/`
     - Unit tests with >85% coverage for new code -->


### Acceptance Criteria
<!-- Numbered list. Each criterion must be independently verifiable.
     Format: "GIVEN [state], WHEN [action], THEN [outcome]"
     These are the exact conditions the Validator Agent checks. -->

1. GIVEN ... WHEN ... THEN ...
2. GIVEN ... WHEN ... THEN ...
3. GIVEN ... WHEN ... THEN ...


### Size Estimate
<!-- Required for SLA tracking. Pick one: XS / S / M / L / XL
     XS = < 2 hours | S = half day | M = 1 day | L = 2-3 days | XL = requires decomposition -->


### Dependencies
<!-- Issues or systems this task depends on. Use GitHub issue links.
     If no dependencies: "None" -->


### Affected Verticals
<!-- Which engineer vertical(s) own this work?
     Examples: data-pipeline, api-layer, frontend, infrastructure -->


### Testing Strategy
<!-- How will this be validated beyond unit tests?
     Examples:
     - Integration test against staging DB
     - Manual exploratory test for edge case X
     - Data validation: output schema matches expected schema
     If purely unit-testable: "Unit tests only — no integration concerns" -->


### Rollback Plan
<!-- What happens if this goes wrong in production?
     Examples:
     - Feature flag: disable flag X to revert behavior
     - Migration is reversible: run down migration Y
     - No rollback needed: additive change only
     This field is MANDATORY for any database, API contract, or infrastructure change. -->


### [optional] Notes for Agent
<!-- Specific instructions for Builder Agent only.
     Use this for: file paths to modify, function signatures to follow, patterns to reuse.
     Do NOT use this to override constraints or acceptance criteria. -->
```

---

## Field Validation Rules

The Orchestrator checks these automatically at intake:

| Field | Validation Rule |
|---|---|
| Summary | Required. Max 1 sentence. |
| Context | Required. Min 2 sentences. |
| In scope | Required. Min 1 bullet. |
| Out of scope | Required. Explicitly stated or "None — all sub-tasks are in scope". |
| Constraints | Required if `needs-design` is absent. Architect fills if design phase runs. |
| Expected Outputs | Required. Min 1 artifact with file path or API endpoint. |
| Acceptance Criteria | Required. Min 2 criteria. Must use GIVEN/WHEN/THEN format. |
| Size Estimate | Required. Must be XS/S/M/L/XL. |
| Dependencies | Required. "None" is a valid value. |
| Affected Verticals | Required. Min 1. |
| Testing Strategy | Required. |
| Rollback Plan | Required for labels: `db-change`, `api-change`, `infra-change`. Optional otherwise. |

---

## How Agents Consume This Contract

### Architect Agent

Reads: `Context`, `Constraints` (if partial), `Expected Outputs`
Produces: Design options, ADR draft, fills in `Constraints` section

### Builder Agent

Reads: ALL fields
Primary inputs: `Scope`, `Constraints`, `Expected Outputs`, `Acceptance Criteria`, `Notes for Agent`

**Builder Agent behavior rules:**
- Implements only what is listed in `In scope`
- Treats `Constraints` as hard limits — does not negotiate them
- Uses `Acceptance Criteria` as the definition of done for each sub-task
- Stops and creates an escalation comment if it encounters a decision not covered by the contract
- Does not interpret ambiguity — it escalates

### Validator Agent

Reads: `Acceptance Criteria`, `Testing Strategy`, `Expected Outputs`
Produces: A report where each acceptance criterion is marked PASS or FAIL with evidence

The Validator Agent does not interpret acceptance criteria. If a criterion is ambiguous, it marks it as `NEEDS_HUMAN_REVIEW` and flags it to QA.

---

## Task Contract Anti-Patterns

These patterns are rejected at intake or flagged by Orchestrator:

| Anti-Pattern | Why It's Rejected |
|---|---|
| "Improve performance of X" | Not verifiable. Requires specific target (e.g., "<200ms at p95") |
| "Refactor Y" | Not a scope — what specifically changes? What stays the same? |
| "Add tests for Z" | Must specify: what coverage target, what scenarios |
| Acceptance criteria without GIVEN/WHEN/THEN | Not machine-parseable by Validator Agent |
| Missing rollback for DB migration | Production risk — rejected |
| Size XL without sub-issues linked | XL tasks must be decomposed into sub-issues first |

---

## Worked Example

```markdown
## Task Contract

### Summary
Add rate limiting to the /v1/ingest endpoint to prevent abuse.

### Context
The /v1/ingest endpoint currently has no rate limiting. During the incident on 2024-03-01
(see issue #142), a misconfigured client flooded the endpoint causing downstream queue 
backup. Rate limiting will bound the impact of similar events.
ADR reference: docs/adr/ADR-007-rate-limiting-strategy.md

### Scope

**In scope:**
- Implement per-API-key rate limiting on POST /v1/ingest
- Return HTTP 429 with Retry-After header when limit exceeded
- Configurable limit via environment variable INGEST_RATE_LIMIT_RPM (default: 1000)

**Out of scope:**
- IP-based rate limiting (separate issue)
- Rate limit dashboard or metrics (separate issue)
- Changes to authentication logic

### Constraints
- Must use Redis for rate limit counters (already provisioned)
- Must not add >5ms to p99 latency on the happy path
- Must not break existing integration tests in tests/integration/test_ingest.py
- Redis unavailability must fail open (do not block requests if Redis is down)

### Expected Outputs
- New middleware: src/middleware/rate_limit.py
- Updated route registration: src/api/routes.py (add middleware to /v1/ingest)
- Environment variable documented in .env.example
- Unit tests: tests/unit/test_rate_limit.py with >90% coverage

### Acceptance Criteria
1. GIVEN a valid API key with default rate limit, WHEN 1001 requests are made within 60 seconds, THEN the 1001st request returns HTTP 429 with Retry-After header set to the remaining window in seconds.
2. GIVEN Redis is unreachable, WHEN a request arrives at /v1/ingest, THEN the request is processed normally (fail-open behavior).
3. GIVEN INGEST_RATE_LIMIT_RPM=500 is set, WHEN 501 requests are made within 60 seconds, THEN the 501st request returns HTTP 429.
4. GIVEN a request is rate limited, WHEN the 60-second window resets, THEN subsequent requests succeed.

### Size Estimate
M

### Dependencies
- Redis must be accessible in the test environment (see infra issue #198)

### Affected Verticals
api-layer

### Testing Strategy
Unit tests for rate limit logic. Integration test against local Redis instance.
Manual test: confirm fail-open behavior by stopping Redis container during test.

### Rollback Plan
Additive middleware — can be removed by reverting the middleware registration in routes.py.
No database changes. No migration required.

### Notes for Agent
Follow the existing middleware pattern in src/middleware/auth.py for structure.
Use the redis client instance from src/clients/redis_client.py — do not instantiate a new one.
```
