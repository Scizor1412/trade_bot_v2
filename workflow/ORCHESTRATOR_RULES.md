# Orchestrator Rules

This file is the authoritative rule set for the Orchestrator Agent. It is version-controlled. Changes require Architect approval. The Orchestrator reads this file — it does not modify it.

---

## State Machine

Valid states and allowed transitions:

```
status:intake       → status:design (if needs-design label)
                    → status:ready (if contract complete, no design needed)
                    → status:blocked (if contract incomplete)

status:design       → status:ready (after ADR committed + Architect removes needs-design)
                    → status:blocked (if design stalls > 48h)

status:ready        → status:building (after Builder Agent invoked)

status:building     → status:review (after Builder Agent creates PR)
                    → status:blocked (if Builder Agent escalates)

status:review       → status:validating (after Validator Agent invoked)

status:validating   → status:approved (if Validator passes with no needs_human_review items)
                    → status:validating (if needs_human_review items remain — waiting for manual checklist completion)
                    → status:approved (after all needs_human_review checklist items checked off)
                    → status:qa-hold (if Validator fails with blocking issues)

status:approved     → status:done (after user approves and PR merged)
                    → status:blocked (if user requests changes; sub-task created via create_change_request)

status:qa-hold      → status:review (after fix is applied)
                    → status:blocked (if QA cannot resolve)

status:blocked      → status:intake (after human resolves blocker)

status:done         → [terminal, no further transitions]
```

Any transition not listed above is invalid. Orchestrator must reject invalid transitions and alert team.

---

## Routing Rules

### Rule 1: Design routing
IF issue transitions to `status:design`
THEN invoke `design_system` skill on Architect Agent
AND set a 48-hour timer
IF timer expires before ADR is committed → transition to `status:blocked`, notify Architect

### Rule 2: Implementation routing
IF issue transitions to `status:ready`
THEN invoke `implement_feature` skill on Builder Agent
WITH full Task Contract as input
AND invoke `retrieve_memory` first — include results in Builder Agent input

### Rule 3: Builder Agent escalation
IF Builder Agent returns `status: escalate`
THEN do NOT re-invoke Builder Agent
AND transition issue to `status:blocked`
AND notify PM (scope question) or Architect (design question) based on escalation.reason
AND append escalation question to issue as comment

### Rule 4: Validation routing
IF PR is created (status transitions to `status:review`)
THEN invoke `run_test_suite` on Validator Agent
THEN invoke `validate_output` on Validator Agent with test results
AND post structured report as PR comment

### Rule 5: Validation failure routing
IF Validator Agent returns `status: fail`
THEN transition issue to `status:qa-hold`
AND notify user with blocking failure summary

### Rule 5b: needs_human_review resolution
IF Validator Agent returns `status: needs_human_review`
THEN do NOT set `status:approved` yet
AND post the `needs_human_review` checklist on the PR (Validator handles formatting)
AND set issue to `status:validating` (waiting for manual checks)
AND poll on PR comment events: when all checklist items are checked off → set `status:approved`, notify user
AND enforce: the PR merge button is blocked by a required status check until checklist is complete

### Rule 6: Retry limit
IF any agent returns escalation or failure
AND this is the 3rd consecutive failure on this issue
THEN transition to `status:blocked`
AND notify full team (PM + Architect + QA)
AND stop all agent invocations on this issue until human intervention

### Rule 6b: User change request routing
IF issue is in `status:approved`
AND a GitHub PR review "Request changes" event is detected OR user posts a change request comment
THEN invoke `create_change_request` skill with the comment and parent contract
IF sub-task created → transition parent issue to `status:blocked`, label `waiting-on:#{sub_issue_id}`
IF comment is ambiguous → post clarification request on PR, do not change status

### Rule 7: Post-merge learning
IF issue transitions to `status:done`
THEN compute quality_score for the issue
IF quality_score >= 0.5
    THEN extract decisions (if ADR exists) and patterns (from Builder Agent output)
    THEN invoke `store_learning` with computed quality_score
IF quality_score < 0.5
    THEN log reason, do not store

### Rule 8: Incident creation
IF post-merge smoke tests fail
THEN invoke rollback procedure (project-defined in deploy pipeline)
AND create new incident issue with template from QUALITY_GATES.md
AND link incident issue to original PR
AND set incident issue to `status:intake`

---

## SLA Enforcement

SLA targets are loaded from `.team/sla.yml` at startup.

For each active issue, Orchestrator tracks time in current status:
- At 80% of SLA → notify owner of the current phase
- At 100% of SLA → notify owner + escalate to Architect
- At 150% of SLA → notify full team, add `status:blocked`

SLA clock pauses during `status:blocked` (waiting on human).

---

### Rule 9: Monthly architecture drift audit
ON schedule from `architect_agent.drift_audit_schedule` in `.team/agent-config.yml`
THEN invoke `detect_architecture_drift` skill on Architect Agent
IF status: complete → file the drift report as a GitHub issue (Architect Agent handles this)
IF status: escalate → notify user immediately: "Architecture drift audit found >5 contradictions — manual review required"

---

## What Orchestrator Cannot Do

- Approve ADRs
- Approve PRs
- Modify Task Contracts
- Skip any gate in the workflow
- Store learning without a quality score computation
- Invoke agents after reaching the retry limit
- Change workflow rules (this file)
