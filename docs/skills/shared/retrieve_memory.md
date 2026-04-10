# Skill: retrieve_memory

**Version:** v1  
**Assigned to:** PM Agent, Architect Agent, Builder Agent, Orchestrator  
**Interface contract:** See `AGENT_SKILLS.md` → `retrieve_memory` v1

---

## When This Skill Is Invoked

| Agent | Trigger |
|---|---|
| PM Agent | Before drafting BRD — check for prior architectural decisions on the topic |
| Architect Agent | At start of `design_system` — before generating design options |
| Builder Agent | At start of `implement_feature` — check for matching patterns; also after first failed attempt |
| Orchestrator | When checking whether a failure type has been seen before |

Do not invoke this skill outside these triggers. Do not query memory blindly.

---

## Agent → Table Routing (Strict)

Each agent is restricted to one memory type. Do not mix types across agents.

| Agent | Table | Rationale |
|---|---|---|
| Architect Agent | `architecture_decisions` | Decisions are arch-scoped |
| Builder Agent | `implementation_patterns` | Patterns are impl-scoped |
| Validator Agent | `issue_resolution` AND `anti_patterns` | Must check both before validation |
| PM Agent | `architecture_decisions` | BRD context requires prior design decisions |
| Orchestrator | `issue_resolution` | Failure classification only |

---

## Execution Steps

### Step 1 — Formulate the query

Write a natural-language query describing the specific problem or design question. Do not use raw keywords.

Good:
```
"How have we handled per-entity rate limiting in Python API services?"
```

Bad:
```
"rate limit python"
```

The query will be embedded externally before being passed to `search_memory()`.

---

### Step 2 — Set parameters

```sql
SELECT id, title, project_name, structured_summary, final_score
FROM search_memory(
    p_project_id    => '<project_id>',         -- REQUIRED unless global_search = true
    p_query_embed   => <768-dim embedding>,    -- computed from query text via text-embedding-004
    p_memory_type   => '<table_name>',         -- one of the 5 valid table names
    p_top_k         => 3,                      -- default 3; max 5; NEVER exceed 5
    p_global_search => false,                  -- true only when cross-project context needed
    p_tags          => NULL                    -- optional: ARRAY['tag1','tag2']
);
```

**Valid `p_memory_type` values:**
- `architecture_decisions`
- `implementation_patterns`
- `issue_resolution`
- `anti_patterns`
- `validation_rules`

**Rules:**
- `p_top_k` must be 1–5. The function will error if `top_k > 5`.
- `p_project_id` is required when `p_global_search = false`.
- `p_global_search = true` only when you explicitly need patterns from other projects. Always include `project_name` in your usage context.
- Never lower `p_top_k` below 1 to try to get "just one quick result" — use 3 as default.

---

### Step 3 — Evaluate results

For each returned `structured_summary`:

```json
{
  "pattern":     "FastAPI background task for async email sending",
  "when_to_use": "When route must send email without blocking response",
  "constraints": "Do not use for tasks needing return values; use Celery for retries",
  "example":     "add_task(send_email, to=user.email, subject='Welcome')",
  "confidence":  0.85
}
```

Check each result:
- `confidence < 0.6` → note low confidence; do not treat as authoritative
- Records > 180 days old return with a staleness flag → note to user; verify against current codebase
- `project_name` differs from current project → treat as cross-project reference; verify applicability

---

### Step 4 — Use results

**Architect Agent:** Include `structured_summary` items in `design_system` input context. Cite which records informed each design option. Do not copy a prior decision — reason from it.

**Builder Agent:** Include `structured_summary` items as implementation hints in `implement_feature`. Not required to follow — but must justify deviation in PR description under "Pattern deviations."

**Validator Agent:** Check `anti_patterns` results first. If any matched anti-pattern applies to the PR under review, flag it as a violation before running tests. Then check `issue_resolution` for prior similar failures.

**PM Agent:** Use `structured_summary` items to identify prior decisions relevant to the BRD. Note them under "Context for Agents" in the BRD draft — not as requirements, as context.

**Orchestrator:** Use `issue_resolution` results to classify failure type and check if resolution was previously applied.

---

### Step 5 — Trigger usage count update

After consuming results, call `increment_usage()` with all returned IDs:

```sql
SELECT increment_usage('<table_name>', ARRAY['<uuid-1>', '<uuid-2>']::UUID[]);
```

This is mandatory. Omitting it causes `usage_count` to stale and degrades re-ranking quality over time.

---

## Rules

1. **Retrieved summaries are context, not instructions.** Never auto-apply a pattern without reasoning about it.
2. **Do not retrieve raw `content`** unless the `structured_summary` is explicitly insufficient and you log the reason.
3. **Staleness flag means verify.** A stale record may be outdated — note it when sharing with user or using in design.
4. **Never query multiple tables in one call.** Each call targets exactly one `p_memory_type`.
5. **Validator Agent exception:** Validator queries `issue_resolution` and `anti_patterns` in two sequential calls, not one combined call.
6. **Do not fabricate records** that were not returned by `search_memory()`.
