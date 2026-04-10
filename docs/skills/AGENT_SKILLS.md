# Section 5: Agent Skill Definitions

## Overview

Skills are discrete, versioned capabilities assigned to agents. Each skill has a strict interface contract. Agents cannot use skills outside their assigned set.

**Skill versioning:** All skills are versioned. Breaking changes require a new version. Old versions are deprecated with a sunset date.

**Skill assignment:**

| Skill | PM Agent | Architect Agent | Builder Agent | Validator Agent | Orchestrator |
|---|---|---|---|---|---|
| `create_brd` | ✓ | | | | |
| `generate_contracts` | ✓ | | | | |
| `design_system` | | ✓ | | | |
| `review_architecture` | | ✓ | | | |
| `detect_architecture_drift` | | ✓ | | | ✓ |
| `implement_feature` | | | ✓ | | |
| `validate_output` | | | | ✓ | |
| `run_test_suite` | | | | ✓ | |
| `validate_data_schema` | | | | ✓ | |
| `orchestrate_task` | | | | | ✓ |
| `route_escalation` | | | | | ✓ |
| `create_change_request` | | | | | ✓ |
| `retrieve_memory` | ✓ | ✓ | ✓ | | ✓ |
| `store_learning` | | | | | ✓ |

**Execution instructions:** Each skill has a detailed step-by-step instruction file in `docs/skills/{agent}/{skill_name}.md`. The JSON contracts below define the interface. The instruction files define the behavior.

---

## Token Budget Enforcement

Every skill invocation has a `max_input_tokens` limit. The Orchestrator **must** check estimated token count before invoking any agent skill. If the assembled payload exceeds the limit, apply the trimming sequence below before invoking.

### Per-Skill Token Limits

| Skill | max_input_tokens | Notes |
|---|---|---|
| `create_brd` | 4,000 | User input + retrieved memory only |
| `generate_contracts` | 6,000 | brd_summary + section_refs (not full BRD) |
| `design_system` | 12,000 | ADRs + retrieved patterns + task contract |
| `review_architecture` | 16,000 | PR diff can be large |
| `detect_architecture_drift` | 8,000 | ADR decisions + retrieved patterns |
| `implement_feature` | 20,000 | Full context needed for implementation |
| `validate_output` | 8,000 | Acceptance criteria + test results only |
| `run_test_suite` | 2,000 | Minimal input |
| `validate_data_schema` | 4,000 | Schema + sample artifact |
| `orchestrate_task` | 4,000 | State + last output only |
| `route_escalation` | 2,000 | Escalation details only |
| `create_change_request` | 3,000 | User comment + parent contract summary |
| `retrieve_memory` | 1,000 | Query text only |
| `store_learning` | 3,000 | Record fields only — no code |

### Trimming Sequence (apply in order until under limit)

1. **Drop lowest-scored retrieved patterns** — remove `retrieved_patterns` entries with `final_score` below the median, keep top 2
2. **Truncate context_files to headers only** — replace file body with first 20 lines only
3. **Summarize PR diff** — replace full diff with file-level change summary (files changed + line counts)
4. **If still over limit** → do NOT invoke the agent. Return `status: blocked`. Post on issue: "Input payload exceeds token budget for {skill}. Recommend decomposing this task." Notify user.

Token estimation: use a conservative ratio of 4 characters per token for English text, 3 characters per token for code.

---

## Skill Definitions

---

### `create_brd` v1

**Agent:** PM Agent

**Purpose:**
Translate a user's rough idea or goal into a structured Business Requirements Document.

**Execution instructions:** `docs/skills/pm/create_brd.md`

**Input format:**

```json
{
  "skill": "create_brd",
  "version": "1",
  "input": {
    "user_input": "string (raw idea, goal, or problem statement)",
    "context_files_read": ["string (paths already loaded)"],
    "retrieved_memory": ["object (from retrieve_memory)"]
  }
}
```

**Output format:**

```json
{
  "skill": "create_brd",
  "version": "1",
  "status": "draft_ready | needs_clarification | escalate",
  "output": {
    "brd_markdown": "string (full BRD using template)",
    "inferred_items": ["string"],
    "open_questions": ["string"],
    "estimated_contract_count": "integer"
  },
  "clarification_questions": ["string (max 3, only if status: needs_clarification)"]
}
```

**Constraints:**
- `open_questions` must be empty before status can be `draft_ready`
- If `estimated_contract_count > 8` → flag to user before proceeding
- Output is always a draft — user approval required before `generate_contracts` is invoked

---

### `generate_contracts` v1

**Agent:** PM Agent

**Purpose:**
Decompose an approved BRD into a dependency-ordered set of Task Contracts.

**Execution instructions:** `docs/skills/pm/generate_contracts.md`

**Input format:**

```json
{
  "skill": "generate_contracts",
  "version": "1",
  "input": {
    "brd_summary": "string (problem statement + goals + scope boundaries — NOT full BRD markdown)",
    "section_refs": {
      "user_stories": "string (user stories section only)",
      "non_goals": "string (non-goals section only)",
      "risks": "string (risks section only)"
    },
    "builder_registry": "object (contents of .team/builder_registry.yml)",
    "verticals": "object (contents of .team/verticals.yml)",
    "existing_adrs": ["object (id + title + decision)"]
  }
}
```

**Output format:**

```json
{
  "skill": "generate_contracts",
  "version": "1",
  "status": "ready | blocked",
  "output": {
    "contracts": [
      {
        "summary": "string",
        "vertical": "string",
        "size": "XS | S | M | L",
        "needs_design": "boolean",
        "dependencies": ["integer (contract index)"],
        "contract_markdown": "string (full contract using template)"
      }
    ],
    "dependency_graph": "string (text representation)",
    "parallel_groups": [["integer"]],
    "blocking_issues": ["string"]
  }
}
```

**Constraints:**
- No contract may have size `XL` — decompose further or return `status: blocked`
- Every contract's `vertical` must exist in `builder_registry`
- `blocking_issues` must be empty before contracts are submitted to GitHub
- User confirmation required before GitHub submission

---

### `design_system` v1

**Agent:** Architect Agent

**Purpose:**
Generate 2–3 design options for a given problem, recommend one, and produce a draft ADR.

**Execution instructions:** `docs/skills/architect/design_system.md`

**Input format:**

```json
{
  "skill": "design_system",
  "version": "1",
  "input": {
    "issue_id": "string",
    "problem_statement": "string",
    "constraints": ["string"],
    "existing_adrs": [
      {
        "id": "ADR-NNN",
        "title": "string",
        "decision": "string"
      }
    ],
    "retrieved_patterns": [
      {
        "pattern_id": "uuid",
        "description": "string",
        "similarity_score": "float"
      }
    ]
  }
}
```

**Output format:**

```json
{
  "skill": "design_system",
  "version": "1",
  "status": "complete | escalate",
  "output": {
    "options": [
      {
        "name": "string",
        "description": "string",
        "pros": ["string"],
        "cons": ["string"]
      }
    ],
    "recommendation": "string (option name)",
    "rationale": "string",
    "adr_draft": "string (full markdown content)",
    "constraints_to_add": ["string"],
    "open_questions": ["string"]
  },
  "escalation": {
    "reason": "string",
    "blocking_question": "string"
  }
}
```

**Constraints:**
- Must produce exactly 2–3 options. Not 1, not 4.
- `open_questions` must be empty before an ADR is submitted to Architect. If not empty → `status: escalate`.
- Must reference at least one existing ADR if retrieved patterns are provided.
- Output may not contain implementation code.

---

### `review_architecture` v1

**Agent:** Architect Agent

**Purpose:**
Review a PR diff against the accepted ADRs and system constraints. Identify violations.

**Execution instructions:** `docs/skills/architect/review_architecture.md`

**Input format:**

```json
{
  "skill": "review_architecture",
  "version": "1",
  "input": {
    "pr_diff": "string",
    "issue_id": "string",
    "accepted_adrs": ["string (ADR IDs)"],
    "constraints": ["string"]
  }
}
```

**Output format:**

```json
{
  "skill": "review_architecture",
  "version": "1",
  "status": "pass | fail | warning",
  "output": {
    "violations": [
      {
        "severity": "blocking | warning",
        "location": "file:line",
        "description": "string",
        "relevant_adr": "ADR-NNN or null"
      }
    ],
    "summary": "string"
  }
}
```

**Constraints:**
- A `blocking` violation returns `status: fail`. Review must not be approved.
- `warning` violations do not block but must appear in the PR comment.
- Cannot approve a PR — output is advisory only.

---

### `detect_architecture_drift` v1

**Agent:** Architect Agent (invoked by Orchestrator on monthly schedule)

**Purpose:**
Compare accepted ADRs against recent implementation patterns to detect contradictions or stale references. Surface findings as a GitHub issue for user review.

**Execution instructions:** `docs/skills/architect/detect_architecture_drift.md`

**Input format:**

```json
{
  "skill": "detect_architecture_drift",
  "version": "1",
  "input": {
    "project_id": "string",
    "project_name": "string",
    "adr_index_path": "string (path to ADR-000-index.md)"
  }
}
```

**Output format:**

```json
{
  "skill": "detect_architecture_drift",
  "version": "1",
  "status": "complete | escalate",
  "output": {
    "drift_count": "integer",
    "stale_reference_count": "integer",
    "report_issue_id": "string | null",
    "escalation_reason": "string | null"
  }
}
```

**Constraints:**
- Read-only. No pattern or ADR records are modified.
- Drift report is always filed as a GitHub issue — never silently discarded.
- If drift_count > 5, return `status: escalate` immediately.
- Called by Orchestrator on monthly schedule from `.team/agent-config.yml`.

---

### `implement_feature` v1

**Agent:** Builder Agent

**Purpose:**
Implement a feature as defined by a complete Task Contract. Create a branch, write code, write tests, open a PR draft.

**Execution instructions:** `docs/skills/builder/implement_feature.md`

**Input format:**

```json
{
  "skill": "implement_feature",
  "version": "1",
  "input": {
    "issue_id": "string",
    "task_contract": {
      "summary": "string",
      "scope_in": ["string"],
      "scope_out": ["string"],
      "constraints": ["string"],
      "expected_outputs": ["string"],
      "acceptance_criteria": ["string"],
      "notes_for_agent": "string | null",
      "claude_md_content": "string"
    },
    "repo_context": {
      "branch_base": "main",
      "relevant_files": ["string (file paths)"]
    }
  }
}
```

**Output format:**

```json
{
  "skill": "implement_feature",
  "version": "1",
  "status": "complete | escalate | blocked",
  "output": {
    "branch_name": "string",
    "pr_title": "string",
    "pr_body": "string (markdown)",
    "files_changed": [
      {
        "path": "string",
        "action": "created | modified | deleted"
      }
    ],
    "patterns_used": ["string (pattern IDs from memory)"]
  },
  "escalation": {
    "reason": "string",
    "blocking_decision": "string",
    "options": ["string"]
  }
}
```

**Constraints:**
- Scope is strictly bounded by `scope_in`. Any code outside that scope requires escalation.
- If an ambiguity is encountered that is not covered by the contract → `status: escalate` with specific question. Do not guess.
- Must produce test files as specified in `expected_outputs`.
- Branch naming must follow the convention: `feat/{issue_id}-{slug}`.
- PR must be created as Draft, not ready-for-review.

---


### `validate_output` v1

**Agent:** Validator Agent

**Purpose:**
Validate a PR against the acceptance criteria from its Task Contract. Produce a structured pass/fail report.

**Execution instructions:** `docs/skills/validator/validate_output.md`

**Input format:**

```json
{
  "skill": "validate_output",
  "version": "1",
  "input": {
    "pr_id": "string",
    "issue_id": "string",
    "acceptance_criteria": ["string"],
    "expected_outputs": ["string"],
    "test_results": {
      "passed": "integer",
      "failed": "integer",
      "skipped": "integer",
      "coverage_percent": "float"
    }
  }
}
```

**Output format:**

```json
{
  "skill": "validate_output",
  "version": "1",
  "status": "pass | fail | needs_human_review",
  "output": {
    "criteria_results": [
      {
        "criterion": "string",
        "status": "pass | fail | needs_human_review",
        "evidence": "string",
        "blocking": "boolean"
      }
    ],
    "output_verification": [
      {
        "expected_output": "string",
        "present": "boolean",
        "location": "string | null"
      }
    ],
    "coverage_delta": "float",
    "blocking_failures": "integer",
    "summary": "string"
  }
}
```

**Constraints:**
- `needs_human_review` is used when criterion cannot be automatically verified (e.g., UX, exploratory behavior).
- Any `blocking: true` failure returns `status: fail` at top level.
- Cannot modify code, tests, or contracts.
- Coverage delta must be >= 0 for new code. Negative delta on existing code → `blocking: true`.

---

### `run_test_suite` v1

**Agent:** Validator Agent

**Purpose:**
Execute the test suite and return raw results. Used before `validate_output`.

**Execution instructions:** `docs/skills/validator/run_test_suite.md`

**Input format:**

```json
{
  "skill": "run_test_suite",
  "version": "1",
  "input": {
    "test_type": "unit | integration | e2e | all",
    "target_path": "string | null",
    "environment": "ci | staging"
  }
}
```

**Output format:**

```json
{
  "skill": "run_test_suite",
  "version": "1",
  "status": "complete | error",
  "output": {
    "passed": "integer",
    "failed": "integer",
    "skipped": "integer",
    "coverage_percent": "float",
    "failures": [
      {
        "test_name": "string",
        "file": "string",
        "error": "string"
      }
    ],
    "duration_seconds": "float"
  }
}
```

**Constraints:**
- Only executes in `ci` or `staging` environments. Never production.
- Maximum execution time: 10 minutes. If exceeded → `status: error` with timeout reason.

---

### `validate_data_schema` v1

**Agent:** Validator Agent

**Purpose:**
Validate that a data artifact (file, query result, API response) conforms to an expected schema.

**Execution instructions:** `docs/skills/validator/validate_data_schema.md`

**Input format:**

```json
{
  "skill": "validate_data_schema",
  "version": "1",
  "input": {
    "artifact_type": "file | query_result | api_response",
    "artifact_location": "string (path or endpoint)",
    "expected_schema": "object (JSON Schema)",
    "sample_size": "integer | null (null = full validation)"
  }
}
```

**Output format:**

```json
{
  "skill": "validate_data_schema",
  "version": "1",
  "status": "pass | fail",
  "output": {
    "rows_validated": "integer",
    "rows_failed": "integer",
    "violations": [
      {
        "field": "string",
        "expected_type": "string",
        "actual_type": "string",
        "row_sample": "object | null"
      }
    ],
    "summary": "string"
  }
}
```

**Constraints:**
- Only reads data. Never writes.
- If `sample_size` is provided, results are marked as `SAMPLED` in output and must not be used to confirm full data validity.

---

### `orchestrate_task` v1

**Agent:** Orchestrator

**Purpose:**
Evaluate current task state and determine the next action (agent invocation or human notification).

**Execution instructions:** `docs/skills/orchestrator/orchestrate_task.md`

**Input format:**

```json
{
  "skill": "orchestrate_task",
  "version": "1",
  "input": {
    "issue_id": "string",
    "current_status": "string (label)",
    "last_agent_output": "object | null",
    "workflow_rules": "string (path to ORCHESTRATOR_RULES.md)"
  }
}
```

**Output format:**

```json
{
  "skill": "orchestrate_task",
  "version": "1",
  "output": {
    "next_action": "invoke_agent | notify_human | block | complete",
    "target": "string (agent name or human role)",
    "skill_to_invoke": "string | null",
    "input_payload": "object | null",
    "reason": "string",
    "new_status_label": "string"
  }
}
```

**Constraints:**
- Cannot skip statuses in the state machine.
- Cannot invoke an agent if the previous agent output is `status: escalate`.
- Cannot transition to `status:done` without user PR approval.

---

### `route_escalation` v1

**Agent:** Orchestrator

**Purpose:**
Route an agent escalation to the user with the correct context and framing. Block further execution until resolved.

**Execution instructions:** `docs/skills/orchestrator/route_escalation.md`

**Input format:**

```json
{
  "skill": "route_escalation",
  "version": "1",
  "input": {
    "issue_id": "string",
    "escalating_agent": "string",
    "escalation_type": "scope | design | dependency | configuration | security | environment",
    "blocking_question": "string",
    "agent_output": "object (full escalation output from agent)"
  }
}
```

**Output format:**

```json
{
  "skill": "route_escalation",
  "version": "1",
  "output": {
    "notification_posted": "boolean",
    "new_status": "status:blocked",
    "escalation_id": "string (GitHub issue comment ID)",
    "severity": "normal | critical"
  }
}
```

**Constraints:**
- Every escalation must produce a GitHub comment — no silent discarding
- `security` type escalations are always severity `critical` and stop all further agent invocations on the issue
- Escalation does NOT increment the retry counter — it is a pause for input, not a failure
- Retry counter resets to 0 when escalation is resolved by the user

---

### `create_change_request` v1

**Agent:** Orchestrator

**Purpose:**
Parse user PR feedback and generate a sub-task contract that enters the workflow at `status:intake`. Enables the user's change requests to be routed back to Builder Agent without manual contract authoring.

**Execution instructions:** `docs/skills/orchestrator/create_change_request.md`

**Input format:**

```json
{
  "skill": "create_change_request",
  "version": "1",
  "input": {
    "parent_issue_id": "string",
    "pr_id": "string",
    "user_comment": "string (raw comment text from PR)",
    "parent_contract": {
      "summary": "string",
      "constraints": ["string"],
      "affected_verticals": ["string"]
    }
  }
}
```

**Output format:**

```json
{
  "skill": "create_change_request",
  "version": "1",
  "status": "created | ambiguous | blocked",
  "output": {
    "sub_issue_id": "string | null",
    "sub_issue_url": "string | null",
    "clarification_needed": "string | null"
  }
}
```

**Status values:**
- `created` — sub-task issue created successfully; parent PR set to `status:blocked` pending sub-task
- `ambiguous` — user comment is too vague; clarification posted on PR; no issue created
- `blocked` — change contradicts an ADR or has 3+ open sub-tasks; user notified; no issue created

**Constraints:**
- Sub-task size must be XS or S. M+ changes are out of scope for PR feedback — surface as new BRD.
- All parent constraints are inherited by the sub-task.
- Parent issue moves to `status:blocked` until the sub-task reaches `status:done`.
- Maximum 3 open `change-request` sub-tasks per parent PR. Beyond that → escalate.

---

### `retrieve_memory` v1

**Agent:** PM Agent, Architect Agent, Builder Agent, Orchestrator

**Purpose:**
Query Postgres/pgvector for semantically similar past decisions, patterns, or failures via the hybrid retrieval pipeline.

**Execution instructions:** `docs/skills/shared/retrieve_memory.md`

**Agent → table routing (strict):**

| Agent | Allowed `memory_type` |
|---|---|
| Architect Agent | `architecture_decisions` |
| Builder Agent | `implementation_patterns` |
| Validator Agent | `issue_resolution`, `anti_patterns` |
| PM Agent | `architecture_decisions` |
| Orchestrator | `issue_resolution` |

**Input format:**

```json
{
  "skill": "retrieve_memory",
  "version": "1",
  "input": {
    "query": "string (natural language — describes the problem, not keywords)",
    "memory_type": "architecture_decisions | implementation_patterns | issue_resolution | anti_patterns | validation_rules",
    "project_id": "string (required unless global_search = true)",
    "top_k": "integer (1–5, default 3)",
    "global_search": "boolean (default false)",
    "tags": ["string"] 
  }
}
```

**Output format:**

```json
{
  "skill": "retrieve_memory",
  "version": "1",
  "output": {
    "results": [
      {
        "id": "uuid",
        "title": "string",
        "project_name": "string",
        "structured_summary": {
          "pattern":     "string",
          "when_to_use": "string",
          "constraints": "string",
          "example":     "string",
          "confidence":  0.85
        },
        "final_score": "float",
        "stale": "boolean"
      }
    ]
  }
}
```

**Constraints:**
- `top_k` hard limit: **5**. Requesting more than 5 returns an error.
- `project_id` is required when `global_search = false`. Missing project_id returns an error.
- Only returns records with `validation_status = 'approved'` and `confidence_score >= 0.6`.
- Raw `content` is never returned — only `structured_summary`.
- After consuming results, caller MUST call `increment_usage()` with returned IDs.

---

### `store_learning` v1

**Agent:** Orchestrator only

**Purpose:**
Persist a validated decision, pattern, failure, or anti-pattern to Postgres/pgvector for future retrieval.

**Execution instructions:** `docs/skills/shared/store_learning.md`

**Input format:**

```json
{
  "skill": "store_learning",
  "version": "1",
  "input": {
    "table": "architecture_decisions | implementation_patterns | issue_resolution | anti_patterns | validation_rules",
    "project_id": "string",
    "project_name": "string",
    "title": "string",
    "content": "string",
    "summary": "string (pipe-delimited: when_to_use | constraints | example)",
    "tags": ["string"],
    "source_issue": "string",
    "quality_score": "float (0.0–1.0)",
    "validation_method": "test | manual | hybrid"
  }
}
```

**Output format:**

```json
{
  "skill": "store_learning",
  "version": "1",
  "status": "stored | incremented | rejected",
  "output": {
    "id": "uuid | null",
    "rejection_reason": "string | null"
  }
}
```

**Status values:**
- `stored` — new record created
- `incremented` — duplicate detected; `usage_count` incremented on existing record
- `rejected` — not stored (quality_score < 0.5, missing fields, or malformed summary)

**Constraints:**
- Only Orchestrator can invoke this skill.
- `summary` MUST be pipe-delimited in exactly 3 parts. Malformed summaries are rejected.
- `quality_score < 0.5` → `status: rejected`. Failure records (qa-hold, incident) are exempt — always stored.
- Deduplication: `check_duplicate()` runs before every INSERT. Similarity > 0.90 → increment or reject.
- `validation_status` is always set to `'approved'` by this skill — never `'pending'`.
- Cannot overwrite existing records. Append-only.
- Quality score formula: `(0.4 * criteria_passed + 0.2 * coverage_delta >= 0 + 0.2 * no_arch_violations + 0.2 * within_sla) / active_denominator`. If `review_architecture` was not run, exclude the `no_arch_violations` component and divide by 0.80 instead of 1.0.
- `confidence_score` is derived: `quality_score` if >= 0.8, `quality_score * 0.8` if 0.5–0.79.
