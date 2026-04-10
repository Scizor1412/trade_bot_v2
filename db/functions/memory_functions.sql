-- =============================================================================
-- memory_functions.sql
-- Description: Helper functions for agent memory system
--   1. search_memory()              — hybrid retrieval pipeline (vector + re-rank)
--   2. check_duplicate()            — deduplication check before INSERT
--   3. increment_usage()            — update usage_count after retrieval
--   4. compute_final_score()        — re-ranking score formula
--   5. complete_incident_record()   — one-time null-only update for incident root_cause/resolution
-- =============================================================================

-- =============================================================================
-- FUNCTION: compute_final_score
--
-- Re-ranking score used in Step 2 of the retrieval pipeline.
-- Combines semantic similarity, recency, usage frequency, and confidence.
--
-- Weights:
--   recency_weight = 1 / (1 + days_old / 30)   → decays over ~30-day half-life
--   usage_weight   = 1 + ln(max(usage_count,1)) * 0.1   → log-scaled boost
--   confidence_score is a direct multiplier (0–1)
-- =============================================================================

CREATE OR REPLACE FUNCTION compute_final_score(
    p_similarity      FLOAT,
    p_updated_at      TIMESTAMPTZ,
    p_usage_count     INT,
    p_confidence      NUMERIC
) RETURNS FLOAT AS $$
DECLARE
    recency_weight  FLOAT;
    usage_weight    FLOAT;
BEGIN
    recency_weight := 1.0 / (
        1.0 + EXTRACT(EPOCH FROM (now() - p_updated_at)) / 86400.0 / 30.0
    );
    usage_weight := 1.0 + LN(GREATEST(p_usage_count, 1)) * 0.1;

    RETURN p_similarity * recency_weight * usage_weight * COALESCE(p_confidence, 0.5);
END;
$$ LANGUAGE plpgsql IMMUTABLE;


-- =============================================================================
-- FUNCTION: check_duplicate
--
-- Before any INSERT, call this to detect near-duplicate records.
-- Returns the id and similarity of the closest existing approved record.
-- If similarity > threshold (default 0.90), caller must merge or reject.
--
-- Parameters:
--   p_table      — one of: architecture_decisions, implementation_patterns,
--                           issue_resolution, anti_patterns, validation_rules
--   p_embedding  — the new record's embedding vector
--   p_project_id — must match; dedup is project-scoped
--   p_threshold  — similarity threshold (default 0.90)
--
-- Returns: TABLE(existing_id UUID, existing_title TEXT, similarity FLOAT)
--   Empty result = no duplicate found, safe to insert.
--   Non-empty    = duplicate detected; caller must decide: merge or reject.
-- =============================================================================

CREATE OR REPLACE FUNCTION check_duplicate(
    p_table      TEXT,
    p_embedding  VECTOR(768),
    p_project_id TEXT,
    p_threshold  FLOAT DEFAULT 0.90
) RETURNS TABLE(existing_id UUID, existing_title TEXT, similarity FLOAT) AS $$
BEGIN
    -- Validate table name against known memory tables (prevents SQL injection)
    IF p_table NOT IN (
        'architecture_decisions',
        'implementation_patterns',
        'issue_resolution',
        'anti_patterns',
        'validation_rules'
    ) THEN
        RAISE EXCEPTION 'check_duplicate: invalid table name "%"', p_table;
    END IF;

    RETURN QUERY EXECUTE format(
        'SELECT id, title, (1 - (embedding <=> $1))::FLOAT AS similarity
         FROM %I
         WHERE project_id = $2
           AND validation_status = ''approved''
           AND (1 - (embedding <=> $1)) > $3
         ORDER BY embedding <=> $1
         LIMIT 1',
        p_table
    ) USING p_embedding, p_project_id, p_threshold;
END;
$$ LANGUAGE plpgsql;


-- =============================================================================
-- FUNCTION: increment_usage
--
-- Called after search_memory() returns results.
-- Updates usage_count and updated_at for each returned record.
-- Orchestrator MUST call this with all IDs returned by search_memory().
--
-- Parameters:
--   p_table  — memory table name
--   p_ids    — array of UUIDs to increment
-- =============================================================================

CREATE OR REPLACE FUNCTION increment_usage(
    p_table TEXT,
    p_ids   UUID[]
) RETURNS VOID AS $$
BEGIN
    IF p_table NOT IN (
        'architecture_decisions',
        'implementation_patterns',
        'issue_resolution',
        'anti_patterns',
        'validation_rules'
    ) THEN
        RAISE EXCEPTION 'increment_usage: invalid table name "%"', p_table;
    END IF;

    EXECUTE format(
        'UPDATE %I
         SET usage_count = usage_count + 1,
             updated_at  = now()
         WHERE id = ANY($1)',
        p_table
    ) USING p_ids;
END;
$$ LANGUAGE plpgsql;


-- =============================================================================
-- FUNCTION: search_memory
--
-- Main retrieval pipeline. Called by agents via the retrieve_memory skill.
-- Implements 3-step hybrid retrieval:
--   Step 1 — Vector search: top 20 candidates (approved only, project-scoped)
--   Step 2 — Re-ranking:    compute_final_score per candidate
--   Step 3 — Final cut:     return top p_top_k (hard max: 5)
--
-- Parameters:
--   p_project_id    — required unless p_global_search = true
--   p_query_embed   — embedding of the query text (caller computes externally)
--   p_memory_type   — table to search (one of 5 valid names)
--   p_top_k         — number of results (1–5; rejected if > 5)
--   p_global_search — if true, search all projects (includes project_name in output)
--   p_tags          — optional tag filter (any-match)
--
-- Returns:
--   id, title, project_name, structured_summary (JSONB), final_score
--
-- STRUCTURED SUMMARY FORMAT (built from pipe-delimited summary field):
--   {
--     "pattern":      <title>,
--     "when_to_use":  <summary part 1>,
--     "constraints":  <summary part 2>,
--     "example":      <summary part 3>,
--     "confidence":   <confidence_score>
--   }
-- =============================================================================

CREATE OR REPLACE FUNCTION search_memory(
    p_project_id    TEXT,
    p_query_embed   VECTOR(768),
    p_memory_type   TEXT,
    p_top_k         INT     DEFAULT 3,
    p_global_search BOOLEAN DEFAULT false,
    p_tags          TEXT[]  DEFAULT NULL
) RETURNS TABLE(
    id                 UUID,
    title              TEXT,
    project_name       TEXT,
    structured_summary JSONB,
    final_score        FLOAT
) AS $$
BEGIN
    -- Validation guards
    IF p_top_k > 5 THEN
        RAISE EXCEPTION 'search_memory: top_k cannot exceed 5 (got %)', p_top_k;
    END IF;
    IF p_top_k < 1 THEN
        RAISE EXCEPTION 'search_memory: top_k must be at least 1';
    END IF;
    IF NOT p_global_search AND (p_project_id IS NULL OR p_project_id = '') THEN
        RAISE EXCEPTION 'search_memory: project_id required when global_search = false';
    END IF;
    IF p_memory_type NOT IN (
        'architecture_decisions',
        'implementation_patterns',
        'issue_resolution',
        'anti_patterns',
        'validation_rules'
    ) THEN
        RAISE EXCEPTION 'search_memory: invalid memory_type "%"', p_memory_type;
    END IF;

    RETURN QUERY EXECUTE format(
        -- Step 1 + 2: vector search + re-rank in a single CTE
        'WITH candidates AS (
            SELECT
                id,
                title,
                project_name,
                summary,
                confidence_score,
                usage_count,
                updated_at,
                (1 - (embedding <=> $1))::FLOAT AS similarity
            FROM %I
            WHERE
                validation_status = ''approved''
                AND ($2 OR project_id = $3)
                AND ($4 IS NULL OR tags && $4)
            ORDER BY embedding <=> $1
            LIMIT 20
        ),
        scored AS (
            SELECT
                id,
                title,
                project_name,
                summary,
                confidence_score,
                compute_final_score(
                    similarity,
                    updated_at,
                    usage_count,
                    confidence_score
                ) AS final_score
            FROM candidates
        )
        SELECT
            id,
            title,
            project_name,
            jsonb_build_object(
                ''pattern'',     title,
                ''when_to_use'', TRIM(split_part(summary, ''|'', 1)),
                ''constraints'', TRIM(split_part(summary, ''|'', 2)),
                ''example'',     TRIM(split_part(summary, ''|'', 3)),
                ''confidence'',  COALESCE(confidence_score, 0)
            ) AS structured_summary,
            final_score
        FROM scored
        ORDER BY final_score DESC
        LIMIT $5',
        p_memory_type
    ) USING
        p_query_embed,      -- $1
        p_global_search,    -- $2
        p_project_id,       -- $3
        p_tags,             -- $4
        p_top_k;            -- $5
END;
$$ LANGUAGE plpgsql;


-- =============================================================================
-- EXAMPLE: Insert validated memory (implementation_patterns)
--
-- Rules:
--   1. validation_status MUST be 'approved' — never insert 'pending'
--   2. summary MUST be pipe-delimited: "when_to_use | constraints | example"
--   3. embedding is computed externally (e.g. text-embedding-004 via GOOGLE_API_KEY) on summary
--   4. Run check_duplicate() BEFORE this INSERT
-- =============================================================================

/*
INSERT INTO implementation_patterns (
    project_id,
    project_name,
    title,
    content,
    summary,
    embedding,
    tags,
    created_by,
    validation_status,
    confidence_score,
    validation_method,
    language,
    vertical
) VALUES (
    'proj-acme-api',
    'ACME API Service',
    'FastAPI background task for async email sending',
    'Use BackgroundTasks from fastapi to offload email sending. Inject BackgroundTasks in route handler, call add_task() with the send function and args. Do not await inside the route.',
    'When route must send email without blocking response | Do not use for tasks requiring return values; use Celery for retries | add_task(send_email, to=user.email, subject="Welcome")',
    '[<768-dim float vector>]',
    ARRAY['fastapi', 'background-task', 'email', 'async'],
    'orchestrator-agent',
    'approved',
    0.85,
    'hybrid',
    'python',
    'api-layer'
);
*/


-- =============================================================================
-- EXAMPLE: Deduplication check before insert
--
-- If this returns a row, do NOT insert — either merge content into the
-- existing record (update content, updated_at) or reject entirely.
-- =============================================================================

/*
SELECT existing_id, existing_title, similarity
FROM check_duplicate(
    'implementation_patterns',
    '[<768-dim float vector of new summary>]',
    'proj-acme-api',
    0.90   -- threshold; matches spec dedup_similarity_threshold
);
-- Empty result → safe to insert
-- Non-empty    → duplicate detected → merge or reject
*/


-- =============================================================================
-- EXAMPLE: Hybrid retrieval query (full pipeline)
--
-- Caller flow:
--   1. Compute embedding of query_text externally
--   2. Call search_memory() with the embedding
--   3. Call increment_usage() with the returned IDs
-- =============================================================================

/*
-- Step 1: retrieve
SELECT id, title, project_name, structured_summary, final_score
FROM search_memory(
    'proj-acme-api',                  -- project_id
    '[<768-dim query embedding>]',   -- query embedding
    'implementation_patterns',        -- memory_type
    3,                                -- top_k (max 5)
    false,                            -- global_search
    ARRAY['fastapi', 'async']         -- tags filter (optional)
);

-- Step 2: update usage counts
SELECT increment_usage(
    'implementation_patterns',
    ARRAY['<uuid-1>', '<uuid-2>', '<uuid-3>']::UUID[]
);
*/


-- =============================================================================
-- EXAMPLE: Global cross-project search (global_search = true)
-- Returns project_name in output so agents know the source project.
-- =============================================================================

/*
SELECT id, title, project_name, structured_summary, final_score
FROM search_memory(
    NULL,                              -- project_id ignored when global
    '[<768-dim query embedding>]',
    'architecture_decisions',
    5,
    true,                              -- global_search = true
    NULL
);
*/


-- =============================================================================
-- EXAMPLE: Update usage_count directly (without increment_usage helper)
-- =============================================================================

/*
UPDATE implementation_patterns
SET
    usage_count = usage_count + 1,
    updated_at  = now()
WHERE id = '<record-uuid>';
*/


-- =============================================================================
-- FUNCTION: complete_incident_record
--
-- One-time mutation to fill root_cause and resolution on an issue_resolution
-- record that was stored during an active incident (root_cause was null).
--
-- Rules:
--   1. ONLY operates on issue_resolution table — no other table
--   2. ONLY updates records where root_cause IS NULL — prevents overwriting
--      completed records (idempotent guard)
--   3. Does NOT change validation_status, confidence_score, or any other field
--   4. This is the ONLY allowed mutation on stored memory records besides
--      increment_usage(). All other records are append-only.
--
-- Invoked by: Orchestrator when incident issue transitions to status:done
-- =============================================================================

CREATE OR REPLACE FUNCTION complete_incident_record(
    p_record_id   UUID,
    p_root_cause  TEXT,
    p_resolution  TEXT
) RETURNS VOID AS $$
BEGIN
    -- Validate inputs
    IF p_root_cause IS NULL OR TRIM(p_root_cause) = '' THEN
        RAISE EXCEPTION 'complete_incident_record: p_root_cause must not be null or empty';
    END IF;
    IF p_resolution IS NULL OR TRIM(p_resolution) = '' THEN
        RAISE EXCEPTION 'complete_incident_record: p_resolution must not be null or empty';
    END IF;

    -- Only update if root_cause is currently null (idempotent guard)
    UPDATE issue_resolution
    SET
        root_cause  = p_root_cause,
        resolution  = p_resolution,
        updated_at  = now()
    WHERE id = p_record_id
      AND root_cause IS NULL;

    IF NOT FOUND THEN
        -- Either record doesn't exist, or root_cause already set — both are safe to ignore
        RAISE NOTICE 'complete_incident_record: record % not updated (not found or root_cause already set)', p_record_id;
    END IF;
END;
$$ LANGUAGE plpgsql;


-- =============================================================================
-- EXAMPLE: Complete an incident record after resolution
-- =============================================================================

/*
SELECT complete_incident_record(
    '<incident-record-uuid>',
    'Redis connection pool exhaustion caused by misconfigured max_connections in staging config',
    'Increased max_connections from 10 to 50 in staging config. Added connection pool monitoring alert.'
);
*/
