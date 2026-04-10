# Section 6: Memory & Learning System

## Design Philosophy

The system improves over time by accumulating validated decisions and patterns. It does **not** self-modify behavior. It does **not** autonomously apply learned patterns. Learning surfaces as context — humans and architects decide whether to act on it.

**Core constraints:**
1. Only `approved` records are ever stored or returned.
2. Retrieval is always project-scoped by default.
3. Maximum 5 results per query — quality over quantity.
4. Memory must not degrade over time: deduplication and confidence scoring prevent noise accumulation.

---

## Memory Architecture

```
┌─────────────────────────────────────────────────────┐
│                GitHub (Source of Truth)              │
│    Issues, PRs, ADRs, CODEOWNERS, CLAUDE.md         │
└─────────────────────┬───────────────────────────────┘
                      │ Orchestrator extracts after close
                      ▼
┌─────────────────────────────────────────────────────┐
│              Postgres + pgvector                     │
│                                                     │
│  architecture_decisions — ADR-derived choices        │
│  implementation_patterns — reusable impl approaches  │
│  issue_resolution        — failures + root cause fix │
│  anti_patterns           — bad practices to avoid    │
│  validation_rules        — enforcement references    │
└─────────────────────┬───────────────────────────────┘
                      │ search_memory() SQL function
                      ▼
         Architect Agent   Builder Agent   Validator Agent
         (read-only retrieval; structured_summary only)
```

Orchestrator execution state (retry count, last agent output, SLA timestamps):
- Stored as a hidden HTML comment `<!-- orchestrator-state {...} -->` on the GitHub issue
- No external state store required — GitHub is the only source of truth

---

## Multi-Project Support

Every record in every table **must** include `project_id` and `project_name`.

| Behavior | Rule |
|---|---|
| Default retrieval | Always filtered by `project_id` |
| Cross-project retrieval | Only allowed with `global_search = true`; returns `project_name` in output |
| Project isolation | A Builder Agent on project A cannot retrieve patterns from project B unless `global_search = true` |

---

## Memory Tables

All 5 tables share the same base schema. See `db/migrations/001_memory_schema.sql` for full DDL.

### Base schema (all tables)

| Column | Type | Notes |
|---|---|---|
| `id` | UUID | Primary key |
| `project_id` | TEXT | Indexed; required |
| `project_name` | TEXT | Required |
| `title` | TEXT | Short descriptor |
| `content` | TEXT | Full knowledge record |
| `summary` | TEXT | **Pipe-delimited**: `when_to_use \| constraints \| example` — the only field embedded |
| `embedding` | VECTOR(768) | Computed from `summary` only (text-embedding-004) |
| `tags` | TEXT[] | GIN indexed |
| `created_at` | TIMESTAMPTZ | Auto-set |
| `updated_at` | TIMESTAMPTZ | Auto-updated via trigger |
| `created_by` | TEXT | Agent ID |
| `validation_status` | ENUM | `pending` / `approved` / `rejected` |
| `confidence_score` | NUMERIC(3,2) | 0–1; derived from quality score |
| `validation_method` | ENUM | `test` / `manual` / `hybrid` |
| `usage_count` | INT | Incremented after each retrieval |

**Indexes per table:** HNSW vector index, btree on `project_id`, GIN on `tags`.

---

### Table 1: `architecture_decisions`

**Purpose:** ADR-derived architectural choices.
**Writer:** Orchestrator (after ADR merged). **Reader:** Architect Agent only.
**Trigger:** New system design, major architecture changes.

Additional column: `adr_ref TEXT` — link back to the ADR file.

**Content stores:**
- The decision made (from ADR Decision section)
- Constraints that drove it
- Alternatives rejected and why

**Content does NOT store:** code, file paths, dependency versions.

---

### Table 2: `implementation_patterns`

**Purpose:** Reusable implementation approaches per language/vertical.
**Writer:** Orchestrator (after successful issue close). **Reader:** Builder Agent only.
**Trigger:** Known-pattern tasks or after first failed attempt.

Additional columns: `language TEXT`, `vertical TEXT`, `success_rate NUMERIC(3,2)`.

**Content stores:** what the pattern solves, how it works (approach, not code), when to use, when NOT to use, constraints.

**Example summary (pipe-delimited):**
```
When route must send email without blocking response | Do not use for tasks needing return values; use Celery for retries | add_task(send_email, to=user.email, subject="Welcome")
```

---

### Table 3: `issue_resolution`

**Purpose:** Resolved failure records — what failed, root cause, and fix.
**Writer:** Orchestrator (after qa-hold or incident close). **Reader:** Validator Agent only.
**Trigger:** Always before validation.

Additional columns: `failure_type TEXT`, `root_cause TEXT`, `resolution TEXT`, `success_rate NUMERIC(3,2)`, `source_issue_id TEXT`.

---

### Table 4: `anti_patterns`

**Purpose:** Known bad practices, deprecated designs, failed approaches.
**Writer:** Orchestrator. **Reader:** Validator Agent only.
**Trigger:** Always before validation.

Agents **must actively avoid** any matched anti-pattern. Unlike `issue_resolution` (which describes fixes), `anti_patterns` describes **what never to do**.

Additional columns: `failure_type TEXT`, `deprecated_since TIMESTAMPTZ`, `replacement_title TEXT`, `success_rate NUMERIC(3,2)`.

---

### Table 5: `validation_rules`

**Purpose:** Validation enforcement references (coverage thresholds, arch rules).
**Writer:** Orchestrator (manual approval required). **Reader:** Validator Agent only.
**Trigger:** Optional; Validator Agent may query when encountering unfamiliar rule context.

Additional columns: `rule_type TEXT` (`coverage`, `arch`, `schema`, `security`), `severity TEXT` (`error`, `warning`, `info`).

---

## Embedding Strategy

- **Only `summary` is embedded** — never `content`, raw logs, or full documents.
- `summary` must be pipe-delimited: `<when_to_use> | <constraints> | <example>`
- Each summary represents exactly ONE decision, pattern, failure, or anti-pattern.
- Embedding model: `text-embedding-004` (768 dimensions) via `GOOGLE_API_KEY`.

---

## Incident Record Completion

`issue_resolution` records stored during an active incident have `root_cause = NULL` and `resolution = NULL`. After the incident is resolved:

1. Orchestrator detects incident issue transitioning to `status:done`
2. Orchestrator calls `complete_incident_record(record_id, root_cause, resolution)` — defined in `db/functions/memory_functions.sql`
3. Function only updates records where `root_cause IS NULL` — idempotent, safe to call multiple times
4. This is the **only** allowed mutation on stored records besides `increment_usage()`

This ensures every `issue_resolution` record is complete before it is retrieved by future Validator Agents.

---

## Ingestion Rules

Before any INSERT, the Orchestrator must:

**Step 1 — Validate:**
- `validation_status` MUST be `'approved'` — never insert `'pending'`
- All required fields must be non-null
- `summary` must contain all 3 pipe-delimited parts

**Step 2 — Deduplicate:**
```sql
SELECT existing_id, existing_title, similarity
FROM check_duplicate('<table_name>', <embedding>, '<project_id>', 0.90);
```
- Empty result → safe to insert
- Non-empty (similarity > 0.90) → merge into existing record OR reject; never create duplicate

**Step 3 — Reject if:**
- Similarity > 0.90 with existing record (duplicate)
- `validation_status != 'approved'`
- `summary` is missing or malformed
- `confidence_score` is null or < 0.1

---

## Learning Validation Gate (Confidence Score)

Before storage, the Orchestrator computes a quality score that maps to `confidence_score`:

```
quality_score = (
    0.40 * all_acceptance_criteria_passed   # 1.0 or 0.0
  + 0.20 * coverage_delta_non_negative      # 1.0 or 0.0
  + 0.20 * no_architecture_violations       # 1.0 or 0.0 — only scored if review_architecture ran
  + 0.20 * closed_within_sla               # 1.0 or 0.0
) / active_denominator
```

**`active_denominator`:** Sum of weights for components that were actually evaluated.
- If `review_architecture` ran: `active_denominator = 1.0` (all 4 components)
- If `review_architecture` did NOT run: exclude that component. `active_denominator = 0.80`. Normalize: divide the 3-component sum by 0.80.

This prevents penalizing issues where arch review was not required.

| Quality Score | Action |
|---|---|
| >= 0.8 | Store: `validation_status = 'approved'`, `confidence_score = quality_score` |
| 0.5 – 0.79 | Store: `validation_status = 'approved'`, `confidence_score = quality_score * 0.8` (reduced weight) |
| < 0.5 | Reject. Not stored. |

`issue_resolution` and `anti_patterns` records from failures (qa-hold, rollback, incident): always store as `validation_status = 'approved'` with `confidence_score` derived from resolution quality, so Validator Agent can retrieve them.

---

## Retrieval Pipeline

All retrieval goes through `search_memory()` in `db/functions/memory_functions.sql`.

### 3-Step Hybrid Pipeline

**Step 1 — Vector search:** retrieve top 20 candidates
```sql
-- approved records only; project-scoped unless global_search = true
WHERE validation_status = 'approved'
  AND (global_search OR project_id = ?)
ORDER BY embedding <=> query_embedding
LIMIT 20
```

**Step 2 — Re-ranking (mandatory):**
```sql
final_score = similarity
            * recency_weight       -- 1 / (1 + days_old / 30)
            * usage_weight         -- 1 + ln(max(usage_count, 1)) * 0.1
            * confidence_score
```

**Step 3 — Final cut:** return top `top_k` only (hard max: **5**)

### Retrieval API

```sql
SELECT id, title, project_name, structured_summary, final_score
FROM search_memory(
    p_project_id    => 'proj-acme-api',
    p_query_embed   => <768-dim vector>,
    p_memory_type   => 'implementation_patterns',
    p_top_k         => 3,             -- max 5
    p_global_search => false,
    p_tags          => ARRAY['fastapi']  -- optional
);
```

**Rejection rules:**
- `top_k > 5` → error
- `project_id` missing AND `global_search = false` → error

### Structured Summary Output (mandatory)

Every result returns `structured_summary` as JSONB — never raw `content`:

```json
{
  "pattern":     "<title>",
  "when_to_use": "<summary part 1>",
  "constraints": "<summary part 2>",
  "example":     "<summary part 3>",
  "confidence":  0.85
}
```

### After Retrieval

The Orchestrator MUST call `increment_usage()` with all returned IDs:
```sql
SELECT increment_usage('implementation_patterns', ARRAY['<uuid-1>', '<uuid-2>']::UUID[]);
```

---

## Agent Retrieval Rules

| Agent | Table | Trigger | top_k |
|---|---|---|---|
| Architect Agent | `architecture_decisions` | New design or major arch change | 3 |
| Builder Agent | `implementation_patterns` | Known-pattern task OR after first failed attempt | 3 |
| Validator Agent | `issue_resolution` + `anti_patterns` | Always before validation | 3 each |
| PM Agent | `architecture_decisions` | Before drafting BRD | 3 |

**All agents must NOT:**
- Query memory blindly (must have a specific query)
- Mix memory types in a single call
- Retrieve more than 5 entries
- Retrieve raw `content` unless explicitly required

---

## Proactive Memory Pre-Fetch

When `orchestrate_task` receives a new GitHub issue, the Orchestrator pre-fetches relevant memory and attaches it to the issue body under `## Agent Context`.

**Pre-fetch sequence:**
1. Extract tags and vertical from issue labels
2. Call `search_memory()` for the relevant table (based on issue type)
3. Append `structured_summary` results to the issue body

**Benefits:**
- Agents read pre-fetched context from issue body instead of querying DB
- Reduces redundant retrieval calls
- Lowers token usage (structured summaries, not raw content)

---

## Decay / Freshness

Records are not deleted when they become stale — they deprioritized via the re-ranking formula:
- `recency_weight` decays on a ~30-day half-life
- Records older than 180 days receive a `staleness_flag` in the retrieval output
- Agents must note staleness to the user when acting on stale context

---

## System Anti-Patterns (Explicitly Prevented)

| Anti-Pattern | Prevention |
|---|---|
| Storing unvalidated data | `validation_status = 'approved'` enforced at INSERT |
| Blind retrieval | `search_memory()` requires explicit `memory_type` and `project_id` |
| Retrieval overflow | Hard `top_k` cap of 5 in `search_memory()`; error on `top_k > 5` |
| Duplicate knowledge | `check_duplicate()` blocks similarity > 0.90 |
| Cross-project pollution | All queries filter by `project_id` by default |
| Stale patterns as current truth | `recency_weight` decay + staleness flag at 180 days |
| Memory degradation | Only `approved` records returned; failed tasks stored separately |
| Agents applying patterns as instructions | `structured_summary` is context only; agents cite, not execute |
| Self-modification of workflow | Memory stores context and patterns; workflow rules are in files, not DB |

---

## Schema Migrations

Memory schema is version-controlled in `db/migrations/`.
Functions are in `db/functions/`.
Architect must approve any schema change via ADR before migration is applied.
