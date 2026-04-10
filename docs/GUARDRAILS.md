# Section 8: Guardrails & Failure Modes

## How This System Can Fail

Failures fall into three categories:

1. **Agent failures** — agents produce wrong, incomplete, or out-of-scope output
2. **Process failures** — workflow steps are skipped or circumvented
3. **Structural failures** — the system drifts from its own rules over time

Each is addressed below with specific prevention mechanisms.

---

## Agent Failure Modes

### Builder Agent: Scope Creep

**What happens:** Builder Agent makes changes outside the defined scope (e.g., refactors code not mentioned in the contract, adds dependencies, modifies neighboring modules).

**How it causes damage:**
- Introduces unreviewed changes
- Breaks existing tests in unrelated modules
- ADR violations go undetected if Engineer review is shallow

**Prevention:**
- Task Contract `scope_out` field is explicit. Builder Agent must treat it as a hard limit.
- Validator Agent runs `review_architecture` to detect out-of-scope file changes.
- Engineer review checklist includes: "Is every changed file within scope?"
- CI import cycle check detects unintended new dependencies.

**Detection:** Validator Agent flags files changed that are not referenced in `expected_outputs` or `scope_in`.

---

### Builder Agent: Ambiguity Resolution Without Escalation

**What happens:** Builder Agent guesses when it encounters an ambiguous requirement, instead of escalating.

**How it causes damage:**
- Silently implements the wrong behavior
- Passes validation (acceptance criteria were ambiguous too)
- Discovered late in QA or production

**Prevention:**
- Builder Agent skill definition: any unresolvable ambiguity → `status: escalate` with specific question
- Orchestrator detects escalation and routes to PM or Architect — not back to Builder Agent
- PR description must include: "Decisions made during implementation" section. Any decision not in the contract must be listed.

**Detection:** Builder Agent escalation output is logged. Orchestrator tracks escalation rate per issue — high rate indicates weak contracts.

---

### Architect Agent: Overconfident Design

**What happens:** Architect Agent proposes a design that sounds authoritative but is based on incomplete retrieval or hallucinated constraints.

**How it causes damage:**
- Architect trusts the output and commits an ADR that is architecturally wrong
- This then cascades into all downstream tasks

**Prevention:**
- Architect Agent output is always `proposed` status. Never directly committed.
- Architect must edit and own every ADR. Verbatim commits are flagged.
- `open_questions` field in design output must be empty before submission. If not → escalation required.
- Retrieved memory is cited inline. Architect can trace what context the agent used.

**Detection:** Architect review is a required step — not optional. ADR approval is a human action.

---

### Validator Agent: False Pass

**What happens:** Validator Agent marks acceptance criteria as passed when they are not (e.g., ambiguous criterion evaluated too loosely).

**How it causes damage:**
- Broken behavior ships to production
- Trust in automated validation erodes

**Prevention:**
- Acceptance criteria must use GIVEN/WHEN/THEN format — reduces ambiguity in automated evaluation
- Ambiguous criteria → `needs_human_review` status, not auto-pass
- QA Engineer reviews Validator report on every PR — not just failures
- Smoke tests in Gate 4 catch false passes from Gate 2

**Detection:** QA marks `needs_human_review` items manually. Post-incident reviews check if the Validator reported correctly.

---

### Orchestrator: Infinite Loop

**What happens:** Orchestrator routes a task back to the same agent repeatedly (e.g., Builder Agent escalates → routed back to Builder Agent).

**How it causes damage:**
- Task never completes
- Agent execution costs accumulate
- Human is not notified

**Prevention:**
- Orchestrator tracks retry count per task step in the `<!-- orchestrator-state -->` GitHub issue comment
- Hard limit: 3 retries per step before forcing `status:blocked` and human escalation
- Escalation from an agent always routes to a human role, never back to an agent
- Orchestrator workflow rules are in a file (`workflow/ORCHESTRATOR_RULES.md`), not evaluated dynamically

**Detection:** Any task with > 3 state transitions without a label change → Orchestrator alert to team.

---

## Process Failure Modes

### Skipping the Contract Gate

**What happens:** Engineer or PM manually sets a label to bypass intake gate and start implementation.

**How it causes damage:**
- Builder Agent receives incomplete contract
- Escalations cascade
- Work gets done on wrong requirements

**Prevention:**
- GitHub branch protection: PRs cannot reference an issue in `status:building` unless Orchestrator set that status
- Orchestrator is the only actor that changes status labels (enforced by GitHub Actions — direct label changes by humans are logged and alerted on)
- Contract gate is automated: incomplete → blocked, no exceptions

**Detection:** Daily Orchestrator audit: any issue in `status:building` without a completed contract → alert.

---

### Merging Without Validation

**What happens:** Engineer merges a PR without Validator Agent completing, or forces approval despite Gate 2 failures.

**How it causes damage:**
- Untested code in main
- Coverage drops
- Quality degrades silently over sprints

**Prevention:**
- GitHub branch protection: required status checks include `validator-agent-report`
- No merge without both required reviewers (Engineer + QA)
- `status:qa-hold` label on issue blocks merge via branch protection check on linked issue

**Detection:** CI enforces this. No configuration can bypass it without Architect + security team review.

---

## Structural Failure Modes

### Architecture Drift

**What happens:** Over time, implementation diverges from ADRs. Each PR makes a small exception. Eventually the system looks nothing like its documented design.

**How it causes damage:**
- New engineers build on assumptions that no longer hold
- Memory system retrieves outdated patterns as valid
- Incidents become harder to diagnose

**Prevention:**
- ADRs are immutable once accepted. To change direction → new ADR, not editing the old one
- Architect Agent `review_architecture` skill runs on every PR tagged `arch-review`
- Quarterly architecture audit: Architect reviews top-10 most-changed files against relevant ADRs
- Patterns in memory with `quality_score` drop are flagged for review

**Detection:** Architect Agent generates architecture drift report monthly by comparing live ADRs against Postgres patterns. Drift is surfaced as a `status:intake` issue (not auto-fixed).

---

### Memory Pollution

**What happens:** Low-quality patterns accumulate in Postgres. Agents retrieve them and propagate bad practices.

**How it causes damage:**
- Good patterns get diluted by mediocre ones
- Agents suggest approaches that were marginal, not excellent

**Prevention:**
- Quality gate before storage (see `MEMORY_SYSTEM.md`)
- `quality_score` is immutable after storage. Cannot be inflated retroactively.
- Patterns from failed or rolled-back tasks stored as `valid: false`
- Quarterly review: Architect audits top-20 most-retrieved patterns for continued validity. Outdated patterns set to `valid: false`.

**Detection:** Orchestrator logs pattern retrieval. Patterns retrieved frequently but from low-quality issues flagged for audit.

---

### Skill Definition Drift

**What happens:** Agent skill definitions are modified informally (e.g., PR adds new fields, removes constraints). Behavior changes without team awareness.

**How it causes damage:**
- Agents behave differently than documented
- Reviews assume old behavior
- Trust in agents erodes

**Prevention:**
- Skill definition files in `docs/skills/` require Architect approval (via CODEOWNERS)
- Skill versions are explicit. Breaking changes require a new version, not in-place edits.
- Old skill versions are deprecated, not deleted. Sunset date documented.

**Detection:** CODEOWNERS + PR approval requirement enforces this at merge time.

---

## Guardrail Summary

| Risk | Prevention | Detection |
|---|---|---|
| Builder Agent scope creep | `scope_out` field + arch review | Validator flags out-of-scope files |
| Builder Agent guessing | Mandatory escalation path | PR "decisions made" section |
| Architect Agent hallucination | Human-owned ADR approval | `open_questions` check |
| Validator Agent false pass | GIVEN/WHEN/THEN + QA review | Smoke tests, post-incident review |
| Orchestrator infinite loop | Retry limit (3) + escalation routing | Task state transition audit |
| Contract skipping | Label control via Orchestrator | Daily audit |
| Merge without validation | Branch protection rules | CI required checks |
| Architecture drift | ADR immutability + quarterly audit | Monthly drift report |
| Memory pollution | Quality gate on storage | Pattern audit log |
| Skill definition drift | CODEOWNERS + versioning | PR approval enforcement |
