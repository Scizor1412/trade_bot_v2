# Section 1: Operating Model

## Overview

This is an all-agent development team. There is one human: the user. The user does not execute tasks — agents do. The user's role is to review and approve at three specific gates. Everything between those gates is agent-to-agent.

```
USER (single human)
  ├── Gate 1: Approves BRD        → before contracts are generated
  ├── Gate 2: Approves ADRs       → before design constraints enter the workflow
  └── Gate 3: Approves deployment → before code ships to production

AGENT TEAM (executes everything else)
  ├── PM Agent          → product thinking, BRD, task contracts
  ├── Architect Agent   → system design, ADR drafts, architecture review
  ├── Builder Agent     → implementation, tests, PR creation
  ├── Validator Agent   → test execution, quality gate enforcement
  └── Orchestrator      → workflow routing, state management, SLA enforcement
```

No agent approves its own output. No agent skips a gate. The user does not need to understand implementation details — only whether the BRD reflects their intent and the ADR makes sense for the product.

---

## The Three User Gates

### Gate 1: BRD Approval

**When:** After PM Agent produces a BRD from the user's rough idea
**User action:** Read the BRD. If it correctly captures the problem and goals → approve. If not → give feedback to PM Agent and iterate.
**What happens next:** PM Agent generates Task Contracts. User reviews contracts (spot check or full review — user's choice). Approved contracts enter the workflow as GitHub Issues.

**What the user is NOT approving:** implementation approach, technology choices, task decomposition details. Those come later.

**Hard rule:** No contracts are submitted to GitHub without user confirmation.

---

### Gate 2: ADR Approval

**When:** Architect Agent produces a draft ADR for a design decision
**User action:** Read the ADR. Check: does the recommendation make sense for the product? Are the tradeoffs acceptable? If yes → approve (merge the ADR PR). If no → give feedback to Architect Agent.
**What happens next:** Architect Agent appends constraints to the relevant Task Contract. Orchestrator routes to Builder Agent.

**What the user is NOT approving:** the implementation details inside the approved design. Only the architectural direction.

**Hard rule:** No architectural decision is in effect until the ADR PR is merged by the user.

---

### Gate 3: Deployment Approval

**When:** Validator Agent has passed all quality gates and the PR is ready to merge
**User action:** Review the Validator Agent report. If all criteria pass and no blocking issues exist → approve the PR and trigger deployment.
**What happens next:** Post-merge smoke tests run. If they pass, the task is done. If they fail, Orchestrator creates an incident and the user is notified.

**What the user is NOT approving:** test quality or coverage numbers in detail. The Validator Agent handles that. The user approves the overall go/no-go based on the report summary.

**Hard rule:** Nothing deploys without user PR approval. Branch protection enforces this.

---

## Agent Roles

### PM Agent

**Instructions:** `agents/PM_AGENT.md`
**Model:** claude-opus-4-6
**Invoked by:** User directly

**Purpose:** Translate user goals into a BRD and Task Contracts. Think at the product level — what problem, for whom, how measured.

**Authority:** None. All output is draft until user approves.

**Inputs:** User's rough idea, existing ADRs, memory retrieval, active issues
**Outputs:** BRD draft, Task Contract set (in dependency order)

**Cannot:**
- Submit issues to GitHub without user confirmation
- Make design or implementation decisions
- Approve its own contracts
- Invoke other agents

---

### Architect Agent

**Instructions:** `agents/ARCHITECT_AGENT.md`
**Model:** claude-opus-4-6
**Invoked by:** Orchestrator (design phase only)

**Purpose:** Generate design options, draft ADRs, review PRs for architecture violations.

**Authority:** None. Advisory only. All output requires user approval before taking effect.

**Inputs:** Task contract, relevant ADRs, memory retrieval
**Outputs:** Design options, ADR draft, constraints to append to task contract

**Cannot:**
- Approve its own designs
- Commit ADRs directly
- Write implementation code
- Modify accepted ADRs

---

### Builder Agent

**Instructions:** `agents/BUILDER_AGENT.md` + `.team/builder_registry.yml`
**Model:** Configured per vertical in builder registry (default: `claude-sonnet-4-6`)
**Invoked by:** Orchestrator

**Purpose:** Implement features within the exact scope of the Task Contract. Create PRs.

**Authority:** None on design. Execution only within approved scope.

**Inputs:** Full Task Contract, CLAUDE.md, relevant patterns from memory
**Outputs:** Feature branch, code, tests, PR draft

**Cannot:**
- Make scope or design decisions
- Approve or merge PRs
- Touch files listed as off-limits in CLAUDE.md
- Proceed past an ambiguity — must escalate

---

### Validator Agent

**Instructions:** `agents/VALIDATOR_AGENT.md`
**Model:** Lightweight model (validation is structured, not generative)
**Invoked by:** Orchestrator (on every PR, on post-merge smoke tests)

**Purpose:** Run tests, evaluate acceptance criteria, produce structured pass/fail report.

**Authority:** Can block merges via required status checks. Cannot approve merges.

**Inputs:** PR diff, acceptance criteria, test suite
**Outputs:** Structured validation report (pass/fail per criterion), PR comment

**Cannot:**
- Modify code or tests
- Interpret ambiguous criteria as passing
- Run against production
- Override user's deployment decision

---

### Orchestrator

**Instructions:** `agents/ORCHESTRATOR_AGENT.md`
**Rules:** `workflow/ORCHESTRATOR_RULES.md`
**Model:** claude-haiku-4-5-20251001
**Invoked by:** GitHub Actions on state transitions

**Purpose:** Route tasks through the workflow. Enforce state machine. Select correct Builder Agent per vertical. Enforce SLA timers. Trigger learning capture.

**Authority:** Controls agent invocation and label state. Cannot modify contracts, approve work, or skip gates.

**Inputs:** Current issue state, workflow rules, builder registry
**Outputs:** Next action directive, agent invocation, human notifications

**Cannot:**
- Skip any gate
- Route to a builder not in the registry
- Invoke agents after retry limit is reached
- Store learning without quality score computation

---

## Interaction Map

```
User
 │
 ├─ gives rough idea
 │       ↓
 │   PM Agent
 │   produces BRD
 │       ↓
 ├─[GATE 1] User approves BRD
 │       ↓
 │   PM Agent
 │   produces Task Contracts
 │       ↓
 ├─[GATE 1b] User confirms → GitHub Issues created
 │       ↓
 │   Orchestrator
 │   detects new issues, runs intake gate
 │       ↓
 │   ┌── needs-design? ──YES──→ Architect Agent drafts ADR
 │   │                              ↓
 │   │                      ├─[GATE 2] User approves ADR (merges PR)
 │   │                              ↓
 │   │                         Orchestrator adds constraints to contract
 │   │
 │   └── NO (or after ADR approved)
 │           ↓
 │       Builder Agent
 │       implements feature, creates PR draft
 │           ↓
 │       Validator Agent
 │       runs all quality gates, posts report
 │           ↓
 ├─[GATE 3] User reviews report, approves PR
 │           ↓
 │       Merge + deploy
 │           ↓
 │       Validator Agent
 │       runs smoke tests
 │           ↓
 │       PASS → Orchestrator closes issue, captures learning
 │       FAIL → Orchestrator rollback, creates incident issue → back to User
```

---

## Issue Label State Machine

Labels encode workflow state. Only the Orchestrator changes them. Human label changes are logged and reverted.

```
status:intake       → contract submitted, awaiting intake gate
status:design       → Architect Agent invoked, ADR in progress
status:ready        → approved for implementation
status:building     → Builder Agent active
status:review       → PR open, Validator Agent running
status:validating   → Validator Agent running
status:approved     → all automated gates passed, awaiting user PR approval
status:done         → deployed and closed
status:blocked      → waiting on human input (user, escalation)
status:qa-hold      → Validator failed with blocking issues
```

The user interacts with two labels only:
- Approving a BRD: add `brd:approved` to the BRD issue
- Approving a PR: standard GitHub PR review approval

Everything else is Orchestrator-controlled.
