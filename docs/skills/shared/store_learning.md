# Skill: store_learning

**Version:** v1  
**Agent:** Orchestrator only  
**Interface contract:** See `AGENT_SKILLS.md` → `store_learning` v1

---

## When This Skill Is Invoked

After an issue transitions to `status:done` (post-merge, smoke tests passed).

Also invoked when an issue hits `status:qa-hold`, is rolled back, or creates an incident — to store failure records in `issue_resolution` and `anti_patterns`.

---

## Execution Steps

### Step 1 — Compute the quality score

This is mandatory. Do not store without a score.

```
quality_score = (
    0.40 * all_acceptance_criteria_passed      # from Validator Agent report: all PASS, none FAIL
  + 0.20 * coverage_delta_non_negative         # from Validator Agent report: delta >= 0
  + 0.20 * no_architecture_violations          # from review_architecture output: no BLOCKING violations
                                               # SKIP this component if review_architecture was not run
  + 0.20 * closed_within_sla                   # time from status:ready to status:done <= SLA target
) / active_denominator
```

Each component is 1.0 (met) or 0.0 (not met). No partial credit.

**`active_denominator`:**
- `review_architecture` ran (issue had `arch-review` label): `active_denominator = 1.0`
- `review_architecture` did NOT run: exclude that component, `active_denominator = 0.80`
- Final formula when arch review skipped: `(0.40*a + 0.20*b + 0.20*c) / 0.80`

**Map quality score to `confidence_score`:**

| Quality Score | Action | `confidence_score` |
|---|---|---|
| >= 0.8 | Store: `validation_status = 'approved'` | = `quality_score` |
| 0.5–0.79 | Store: `validation_status = 'approved'` (reduced weight in retrieval) | = `quality_score * 0.8` |
| < 0.5 | Do not store. Log: "Learning rejected for issue #{id}: quality_score={n}" | — |

**Determine `validation_method`:**
- All 4 quality score components verified automatically → `test`
- Any component required manual user judgment → `manual`
- Mix of automated and manual → `hybrid`

**For failure records** (qa-hold, rollback, incident): skip quality score. Store with `validation_status = 'approved'`, `confidence_score = 0.5` (these are always useful for Validator). Quality score = 0 for audit purposes.

---

### Step 2 — Extract what to store

**For completed issues → `architecture_decisions`**  
Extract if an ADR was produced for this issue:
- `title`: ADR title (short)
- `content`: decision text from ADR Decision + Rationale sections combined
- `summary` (pipe-delimited): `<when this decision applies> | <constraints it introduces> | <example scenario>`
- `tags`: affected verticals + domain tags from the ADR
- `adr_ref`: the ADR file path or ID

**For completed issues → `implementation_patterns`**  
Extract from Builder Agent's `patterns_used` field in the PR:
- For each cited pattern ID: if the issue passed all gates, call `increment_usage()` on the existing record — do NOT create a new one
- For genuinely new patterns: extract from PR description's "Decisions made during implementation" section, only if behavioral, reusable, and non-obvious
- `title`: short pattern name
- `content`: what the pattern solves, how it works (approach, not code), when to use, when NOT to use, constraints
- `summary` (pipe-delimited): `<when to use> | <constraints> | <example>`
- `language` + `vertical`: from builder_registry.yml entry used for this task

**For failed issues → `issue_resolution`**  
Extract:
- `title`: short descriptor of what failed
- `content`: full description — what happened, root cause, resolution
- `summary` (pipe-delimited): `<when this failure occurs> | <root cause pattern> | <how to resolve>`
- `failure_type`: `validation_failure` | `production_incident` | `architecture_violation` | `escalation_loop`
- `root_cause`: if identified (leave null if unknown)
- `resolution`: what fixed it (leave null if not yet resolved)
- `source_issue_id`: GitHub issue ID

**For repeated failure patterns → `anti_patterns`**  
Extract when the same failure type recurs across 2+ issues:
- `title`: name of the anti-pattern
- `content`: full description — why it's an anti-pattern, what happens when applied, what to do instead
- `summary` (pipe-delimited): `<when this bad pattern occurs> | <why it fails> | <what to do instead>`
- `failure_type`: same classification as `issue_resolution`
- `deprecated_since`: timestamp when the approach was deemed invalid
- `replacement_title`: title of the correct pattern (if stored in `implementation_patterns`)

---

### Step 3 — Check for duplicates

Before creating any new record, call `check_duplicate()`:

```sql
SELECT existing_id, existing_title, similarity
FROM check_duplicate(
    '<table_name>',
    <embedding of new summary>,
    '<project_id>',
    0.90
);
```

| Result | Action |
|---|---|
| Empty (no match) | Safe to INSERT |
| `implementation_patterns` match (similarity > 0.90) | Increment `use_count` on existing record via `increment_usage()`. Do NOT create new record. |
| `architecture_decisions` match, same ADR | Skip — already stored |
| `architecture_decisions` match, different ADR | Store as new record (different decision source) |
| `issue_resolution` or `anti_patterns` match | Store as new record — each failure instance is distinct |

---

### Step 4 — Store

Before INSERT, verify:
1. `validation_status = 'approved'` — never insert `pending`
2. `summary` has all 3 pipe-delimited parts
3. `confidence_score` is set and >= 0.1

Generate the embedding for `summary` using the configured embedding model (`text-embedding-004` via `GOOGLE_API_KEY`, 768 dimensions). Store in the `embedding` column.

```sql
INSERT INTO <table_name> (
    project_id, project_name, title, content, summary, embedding,
    tags, created_by, validation_status, confidence_score, validation_method,
    ...table-specific fields...
) VALUES (...);
```

Set `created_by = 'orchestrator-agent'`.

---

### Step 5 — Confirm

Return the stored record ID(s). Log: `"Learning stored for issue #{id}: {n} records ({types})."`

If storage fails (DB unavailable, embedding error): log the failure. Do not retry automatically. Alert the user that learning capture failed for this issue.

---

## Rules

- Only Orchestrator invokes this skill. No other agent writes to memory.
- Records are append-only. Never update or delete an existing record, with two exceptions:
  1. `increment_usage()` updates `usage_count` and `updated_at` after retrieval
  2. `complete_incident_record()` fills `root_cause` and `resolution` on `issue_resolution` records where `root_cause IS NULL` — called when the incident issue closes
- Do not store code. Store approaches, decisions, and constraints in natural language.
- Do not store file paths or function names — these change. Store the conceptual approach.
- `summary` MUST be pipe-delimited in 3 parts. Malformed summaries produce broken `structured_summary` output in retrieval.
