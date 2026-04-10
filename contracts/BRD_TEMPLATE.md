# BRD Template — Business Requirements Document

The BRD captures the product-level intent for a feature or initiative. It is produced by the PM Agent and approved by the user before any Task Contracts are generated.

A BRD is not a design document. It does not specify how something is built.
A BRD is not a Task Contract. It does not specify acceptance criteria for a specific implementation task.

A BRD is the answer to: **what problem are we solving, why now, and how do we know we solved it?**

---

## Template

```markdown
# BRD: {Feature or Initiative Title}

**Date:** YYYY-MM-DD
**Status:** draft | approved | superseded
**Approved by:** User (date of approval)
**Produces contracts:** #{issue numbers once created}

---

## Problem Statement

<!-- What is the problem being solved?
     Write it as a statement of current pain or gap — not a solution.
     Good: "Users cannot recover access to their account without contacting support."
     Bad: "We need to build a password reset flow." -->


## Why Now

<!-- Why is this the right time to address this problem?
     Examples: user feedback volume, dependency unblocked, business goal deadline.
     If there is no compelling reason, the BRD should be deferred. -->


## Goals

<!-- What does success look like when this is done?
     Each goal must be measurable. -->

1. 
2. 
3. 

## Non-Goals

<!-- What are we explicitly NOT solving with this initiative?
     This prevents scope creep during implementation. -->

- 
- 

---

## User Stories

<!-- Who needs what, and why.
     Format: "As a {user type}, I want to {action} so that {outcome}."
     Include only stories that are IN scope for this BRD. -->

1. As a ..., I want to ... so that ...
2. As a ..., I want to ... so that ...


## Success Metrics

<!-- How will we measure that the goals were achieved?
     Each metric must have a target value and a measurement method. -->

| Metric | Baseline | Target | How Measured |
|---|---|---|---|
|  |  |  |  |


---

## Scope

### In scope
<!-- Features and behaviors included in this initiative. -->
- 

### Out of scope
<!-- Features that are related but explicitly excluded. -->
- 

### Deferred
<!-- Things we want eventually but not in this iteration. Create a separate BRD later. -->
- 


---

## Dependencies

<!-- What must exist or be true before this can be built?
     Reference GitHub issues or external conditions. -->

- 


## Risks

<!-- What could go wrong? What assumptions might be wrong?
     These become constraints in Task Contracts. -->

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
|  |  |  |  |


---

## Context for Agents

<!-- Information the PM Agent, Architect Agent, and Builder Agent need to understand the domain.
     This is NOT implementation guidance. It is domain context.
     Examples:
     - Key terms and their definitions in this domain
     - Business rules that constrain behavior
     - Regulatory or compliance requirements
     - Integration points with external systems -->


---

## Open Questions

<!-- Unresolved questions that the user or Architect must answer before contracts are generated.
     Each question should be addressed before this BRD moves to "approved" status. -->

- [ ] 
```

---

## BRD States

| State | Meaning |
|---|---|
| `draft` | PM Agent produced this, awaiting user review |
| `approved` | User has reviewed and approved — contracts can be generated |
| `superseded` | Replaced by a newer BRD (link provided) |

## BRD Storage

BRDs are stored as GitHub Issues with label `brd` or as files in `docs/brd/` depending on team preference. They must be linkable from the Task Contracts they produce.

The Orchestrator does not read BRDs. BRDs are inputs to the PM Agent only. Task Contracts are what enter the workflow.
