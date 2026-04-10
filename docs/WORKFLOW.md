# Section 2: Collaboration Workflow

## End-to-End Lifecycle

Every unit of work follows this exact sequence. No steps are optional. No steps are reorderable.

---

### Phase 0: BRD (Pre-Workflow — User + PM Agent)

This phase happens outside the Orchestrator. No GitHub Issues exist yet.

**Who:** User + PM Agent

**Steps:**
1. User gives PM Agent a rough idea, goal, or problem statement
2. PM Agent reads existing context: `CLAUDE.md`, accepted ADRs, active issues, memory retrieval
3. PM Agent asks clarifying questions if needed (max 3 at a time)
4. PM Agent produces a BRD draft using `contracts/BRD_TEMPLATE.md`
5. **[USER GATE 1a]** User reviews BRD:
   - If approved → User says so, PM Agent proceeds to contracts
   - If not → User gives feedback, PM Agent revises
6. PM Agent decomposes approved BRD into Task Contracts (dependency-ordered)
7. PM Agent presents contracts to user with dependency graph
8. **[USER GATE 1b]** User confirms → PM Agent submits contracts as GitHub Issues with `status:intake`

**Exit condition:** GitHub Issues created with complete Task Contracts and `status:intake`

**Agents involved:** PM Agent (drafting), Orchestrator does NOT run in this phase

**Hard rule:** No GitHub Issue is created without user confirmation. PM Agent cannot self-submit.

---

### Phase 1: Intake Gate

**Who:** Orchestrator (automated)

**Steps:**
1. Orchestrator detects new issue with `status:intake`
2. Orchestrator checks contract completeness:
   - All required fields present?
   - Acceptance criteria in GIVEN/WHEN/THEN format?
   - `affected_verticals` has a matching entry in `builder_registry.yml`?
   - Size is XS/S/M/L (not XL)?
3. If incomplete → `status:blocked`, user notified with specific missing fields
4. If complete AND no `needs-design` label → `status:ready`
5. If complete AND `needs-design` → `status:design`

**Exit condition:** Issue moves to `status:ready` or `status:design`

**Agents involved:** Orchestrator (routing only)

---

### Phase 2: Design (conditional — only if `needs-design`)

**Who:** Architect, Architect Agent

**Steps:**
1. Orchestrator invokes Architect Agent with:
   - Issue context
   - Relevant past ADRs (retrieved from Postgres/pgvector by similarity)
   - Existing system constraints
2. Architect Agent generates:
   - Design options (2–3 max)
   - Recommended approach with rationale
   - Draft ADR
   - Constraints to append to task contract
3. Orchestrator opens a PR for the draft ADR and notifies the user
4. **[USER GATE 2]** User reviews the ADR PR:
   - If approved → user merges the ADR PR
   - If not → user comments on the PR, Orchestrator re-invokes Architect Agent with feedback
5. Orchestrator detects merged ADR PR:
   - Appends constraints to the GitHub Issue contract
   - Removes `needs-design` label, sets `status:ready`

**Exit condition:** ADR PR merged by user, constraints added to issue, `status:ready`

**Agents involved:** Architect Agent (drafting), Orchestrator (routing)

**Hard rule:** ADR PR is never merged by an agent. Only the user merges it.

---

### Phase 3: Implementation

**Who:** Builder Agent

**Steps:**
1. Orchestrator detects `status:ready`
2. Orchestrator reads `builder_registry.yml` and selects the Builder Agent for the task's vertical
3. If no registry entry → `status:blocked`, user notified
4. Orchestrator invokes the correct Builder Agent with the complete Task Contract
5. Builder Agent executes:
   - Creates feature branch: `feat/{issue-number}-{slug}`
   - Implements within stated scope
   - Writes tests as specified in acceptance criteria
   - Creates PR draft with structured description
   - Stops and escalates to user if it encounters an ambiguity not covered by the contract
6. Orchestrator sets issue to `status:review`

**Exit condition:** PR created, `status:review` label set, user notified

**Agents involved:** Builder Agent (execution), Orchestrator (routing + monitoring)

**Hard rule:** Builder Agent does not make scope decisions. Any out-of-scope need → escalation to user → new issue.

---

### Phase 4: Automated Validation

**Who:** Validator Agent

**Steps:**
1. Orchestrator detects PR creation (or `status:review`)
2. Orchestrator invokes Validator Agent with:
   - PR diff
   - Acceptance criteria from issue contract
   - Test suite configuration
3. Validator Agent runs:
   - Unit tests
   - Integration tests (if defined)
   - Lint / type checking
   - Data validation (if `data-validation` label is present)
   - Coverage delta check
4. Validator Agent generates structured report:
   - Pass/fail per acceptance criterion
   - Coverage delta
   - Blocking vs. non-blocking issues
   - GitHub checklist for any `needs_human_review` criteria
5. If all pass → `status:approved` (pending user review)
6. If any blocking failure → `status:qa-hold`, user notified

**Exit condition:** Validation report attached to PR, status updated

**Agents involved:** Validator Agent (execution), Orchestrator (routing)

---

### Phase 5: User Review & Deployment Approval

**Who:** User

**Steps:**
1. Orchestrator notifies user: "PR #{n} is ready for your review. Validator report: [link]."
2. User reviews the Validator Agent report summary:
   - Are all acceptance criteria passing?
   - Any `needs_human_review` checklist items that need manual verification? (Check them off on the PR)
3. User reviews the PR diff (optional depth — user decides how deep to go)
4. **[USER GATE 3]** If satisfied → user approves and merges the PR
5. If not satisfied → user comments on the PR with specific feedback
6. Orchestrator detects user change request comment, invokes `create_change_request` skill to generate a sub-task contract from the feedback
7. Sub-task enters the workflow at `status:intake`. Cycle repeats from Phase 1 for the sub-task only.

**Exit condition:** User merges the PR

**Agents involved:** Orchestrator (notification and re-routing only)

**Hard rule:** Only the user merges PRs to main. No agent has merge authority.

---

### Phase 6: Merge & Deployment

**Who:** Orchestrator (post-merge), Validator Agent (smoke tests)

**Steps:**
1. Engineer merges PR to main branch
2. CI/CD pipeline runs (project-specific — not defined here)
3. Orchestrator detects merge:
   - Closes GitHub Issue
   - Sets `status:done`
   - Triggers post-merge Validator Agent run on main (smoke tests)
4. If smoke tests fail → rollback triggered, incident issue auto-created
5. If smoke tests pass → deployment confirmed

**Exit condition:** Issue closed, deployment confirmed, smoke tests green

**Agents involved:** Validator Agent (smoke test), Orchestrator (post-merge routing)

---

### Phase 7: Learning Capture (async)

**Who:** Orchestrator, Postgres/pgvector

**Steps:**
1. After issue closes, Orchestrator extracts:
   - Design decisions made (from ADR, if any)
   - Patterns used (from code, detected by Builder Agent)
   - Validation failures encountered and how they were resolved
2. These are written to Postgres with embeddings for future retrieval
3. Learning is tagged with quality score:
   - Only patterns from issues that passed all gates are stored
   - Failed patterns are stored separately with `invalid` flag

**Exit condition:** Learning record committed to Postgres

**Agents involved:** Orchestrator (extraction), Architect Agent (optional tagging)

---

## Workflow Decision Tree (Orchestrator Logic)

```
NEW ISSUE (created by PM Agent after user confirmation)
├── Contract complete?
│   ├── NO  → notify user → status:blocked
│   └── YES
│       ├── vertical in builder_registry.yml?
│       │   ├── NO  → notify user → status:blocked
│       │   └── YES
│       │       ├── needs-design?
│       │       │   ├── YES → invoke Architect Agent → ADR PR → notify user → status:design
│       │       │   │         [USER GATE 2: user merges ADR PR]
│       │       │   └── NO  → status:ready → invoke correct Builder Agent → status:building
│
BUILDER AGENT COMPLETES
├── PR created? 
│   ├── NO (escalation) → notify Engineer + PM → status:blocked
│   └── YES → invoke Validator Agent → status:review
│
VALIDATOR AGENT COMPLETES
├── All gates passed?
│   ├── YES → notify user → status:approved
│   └── NO
│       ├── Blocking failures? → status:qa-hold → notify user
│       └── Non-blocking only → proceed to status:approved with warnings logged
│
HUMAN REVIEW
├── User approved? (all needs_human_review items checked off?)
│   ├── YES → merge
│   └── NO
│       ├── User changes requested → Orchestrator invokes create_change_request → sub-task at status:intake
│       └── Blocking hold → status:qa-hold → user triages
│
POST MERGE
├── Smoke tests pass?
│   ├── YES → status:done → capture learning
│   └── NO  → rollback → create incident issue → notify team
```

---

## SLA Targets (Configurable Per Project)

| Phase | Target Duration | Escalation If Exceeded |
|---|---|---|
| Intake Gate | 24 hours | PM escalated by Orchestrator |
| Design (if needed) | 48 hours | Architect notified |
| Implementation | Based on t-shirt size in contract | Engineer notified at 80% of deadline |
| Validation | 30 minutes (automated) | User notified if >1 hour |
| Human Review | 48 hours | Architect notified |

SLA targets are stored per-project in `.team/sla.yml` (not in this template).
