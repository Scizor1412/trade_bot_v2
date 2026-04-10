-- =============================================================================
-- Migration: 001_memory_schema.sql
-- Description: Production-grade agent memory system — 5-table schema
-- Requires: pgvector extension
-- =============================================================================

-- Enable pgvector
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS "pgcrypto";  -- for gen_random_uuid()

-- =============================================================================
-- VALIDATION STATUS DOMAIN
-- Used by all 5 tables. Enforced at ingestion — only 'approved' records
-- are ever returned by search_memory().
-- =============================================================================

DO $$ BEGIN
    CREATE TYPE validation_status_t AS ENUM ('pending', 'approved', 'rejected');
EXCEPTION WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE validation_method_t AS ENUM ('test', 'manual', 'hybrid');
EXCEPTION WHEN duplicate_object THEN null;
END $$;

-- =============================================================================
-- TABLE 1: architecture_decisions
-- Stores ADR-derived architectural choices.
-- Owner: Architect Agent (write via Orchestrator). Reader: Architect Agent only.
--
-- SUMMARY FORMAT (pipe-delimited, used as embedding input):
--   "<when_to_use> | <constraints> | <example>"
-- =============================================================================

CREATE TABLE IF NOT EXISTS architecture_decisions (
    id                UUID                PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id        TEXT                NOT NULL,
    project_name      TEXT                NOT NULL,
    title             TEXT                NOT NULL,
    content           TEXT                NOT NULL,
    summary           TEXT                NOT NULL,           -- embedding input; pipe-delimited
    embedding         VECTOR(768),                           -- only summary is embedded
    tags              TEXT[]              NOT NULL DEFAULT '{}',
    created_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    updated_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    created_by        TEXT                NOT NULL,
    validation_status validation_status_t NOT NULL DEFAULT 'pending',
    confidence_score  NUMERIC(3,2)        CHECK (confidence_score BETWEEN 0 AND 1),
    validation_method validation_method_t,
    usage_count       INT                 NOT NULL DEFAULT 0,
    -- adr_ref: optional link back to the ADR file that produced this record
    adr_ref           TEXT
);

CREATE INDEX IF NOT EXISTS idx_arch_decisions_project    ON architecture_decisions (project_id);
CREATE INDEX IF NOT EXISTS idx_arch_decisions_tags       ON architecture_decisions USING GIN (tags);
CREATE INDEX IF NOT EXISTS idx_arch_decisions_status     ON architecture_decisions (validation_status);
CREATE INDEX IF NOT EXISTS idx_arch_decisions_embedding  ON architecture_decisions USING hnsw (embedding vector_cosine_ops);

-- =============================================================================
-- TABLE 2: implementation_patterns
-- Stores reusable implementation approaches per language/framework/vertical.
-- Owner: Builder Agent (write via Orchestrator). Reader: Builder Agent only.
--
-- SUMMARY FORMAT (pipe-delimited):
--   "<when_to_use> | <constraints> | <example>"
-- =============================================================================

CREATE TABLE IF NOT EXISTS implementation_patterns (
    id                UUID                PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id        TEXT                NOT NULL,
    project_name      TEXT                NOT NULL,
    title             TEXT                NOT NULL,
    content           TEXT                NOT NULL,
    summary           TEXT                NOT NULL,
    embedding         VECTOR(768),
    tags              TEXT[]              NOT NULL DEFAULT '{}',
    created_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    updated_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    created_by        TEXT                NOT NULL,
    validation_status validation_status_t NOT NULL DEFAULT 'pending',
    confidence_score  NUMERIC(3,2)        CHECK (confidence_score BETWEEN 0 AND 1),
    validation_method validation_method_t,
    usage_count       INT                 NOT NULL DEFAULT 0,
    -- pattern-specific fields
    language          TEXT,               -- e.g. 'python', 'typescript'
    vertical          TEXT,               -- matches builder_registry.yml vertical key
    success_rate      NUMERIC(3,2)        CHECK (success_rate BETWEEN 0 AND 1)
);

CREATE INDEX IF NOT EXISTS idx_impl_patterns_project    ON implementation_patterns (project_id);
CREATE INDEX IF NOT EXISTS idx_impl_patterns_tags       ON implementation_patterns USING GIN (tags);
CREATE INDEX IF NOT EXISTS idx_impl_patterns_status     ON implementation_patterns (validation_status);
CREATE INDEX IF NOT EXISTS idx_impl_patterns_vertical   ON implementation_patterns (vertical);
CREATE INDEX IF NOT EXISTS idx_impl_patterns_embedding  ON implementation_patterns USING hnsw (embedding vector_cosine_ops);

-- =============================================================================
-- TABLE 3: issue_resolution
-- Stores resolved failure records: what failed, root cause, and fix.
-- Owner: Validator Agent (write via Orchestrator). Reader: Validator Agent only.
--
-- SUMMARY FORMAT (pipe-delimited):
--   "<when_to_use> | <constraints> | <example>"
-- =============================================================================

CREATE TABLE IF NOT EXISTS issue_resolution (
    id                UUID                PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id        TEXT                NOT NULL,
    project_name      TEXT                NOT NULL,
    title             TEXT                NOT NULL,
    content           TEXT                NOT NULL,
    summary           TEXT                NOT NULL,
    embedding         VECTOR(768),
    tags              TEXT[]              NOT NULL DEFAULT '{}',
    created_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    updated_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    created_by        TEXT                NOT NULL,
    validation_status validation_status_t NOT NULL DEFAULT 'pending',
    confidence_score  NUMERIC(3,2)        CHECK (confidence_score BETWEEN 0 AND 1),
    validation_method validation_method_t,
    usage_count       INT                 NOT NULL DEFAULT 0,
    -- resolution-specific fields
    failure_type      TEXT,               -- e.g. 'test_failure', 'arch_violation', 'timeout'
    root_cause        TEXT,
    resolution        TEXT,
    success_rate      NUMERIC(3,2)        CHECK (success_rate BETWEEN 0 AND 1),
    source_issue_id   TEXT                -- GitHub issue reference
);

CREATE INDEX IF NOT EXISTS idx_issue_res_project       ON issue_resolution (project_id);
CREATE INDEX IF NOT EXISTS idx_issue_res_tags          ON issue_resolution USING GIN (tags);
CREATE INDEX IF NOT EXISTS idx_issue_res_status        ON issue_resolution (validation_status);
CREATE INDEX IF NOT EXISTS idx_issue_res_failure_type  ON issue_resolution (failure_type);
CREATE INDEX IF NOT EXISTS idx_issue_res_embedding     ON issue_resolution USING hnsw (embedding vector_cosine_ops);

-- =============================================================================
-- TABLE 4: anti_patterns
-- Stores known bad practices, deprecated designs, and failed approaches.
-- Agents MUST query this and actively avoid any matched patterns.
-- Reader: Validator Agent only (always queries before validation).
--
-- SUMMARY FORMAT (pipe-delimited):
--   "<when_to_use> | <constraints> | <example>"
-- Note: for anti-patterns "when_to_use" → "when this failure occurs"
-- =============================================================================

CREATE TABLE IF NOT EXISTS anti_patterns (
    id                UUID                PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id        TEXT                NOT NULL,
    project_name      TEXT                NOT NULL,
    title             TEXT                NOT NULL,
    content           TEXT                NOT NULL,
    summary           TEXT                NOT NULL,
    embedding         VECTOR(768),
    tags              TEXT[]              NOT NULL DEFAULT '{}',
    created_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    updated_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    created_by        TEXT                NOT NULL,
    validation_status validation_status_t NOT NULL DEFAULT 'pending',
    confidence_score  NUMERIC(3,2)        CHECK (confidence_score BETWEEN 0 AND 1),
    validation_method validation_method_t,
    usage_count       INT                 NOT NULL DEFAULT 0,
    -- anti-pattern-specific fields
    failure_type      TEXT,               -- root failure category
    deprecated_since  TIMESTAMPTZ,        -- when the approach became invalid
    replacement_title TEXT,               -- what to use instead
    success_rate      NUMERIC(3,2)        CHECK (success_rate BETWEEN 0 AND 1)
);

CREATE INDEX IF NOT EXISTS idx_anti_patterns_project    ON anti_patterns (project_id);
CREATE INDEX IF NOT EXISTS idx_anti_patterns_tags       ON anti_patterns USING GIN (tags);
CREATE INDEX IF NOT EXISTS idx_anti_patterns_status     ON anti_patterns (validation_status);
CREATE INDEX IF NOT EXISTS idx_anti_patterns_embedding  ON anti_patterns USING hnsw (embedding vector_cosine_ops);

-- =============================================================================
-- TABLE 5: validation_rules
-- Stores validation rules used by Validator Agent.
-- Optional table — records here are enforcement references, not decision data.
-- Reader: Validator Agent only.
--
-- SUMMARY FORMAT (pipe-delimited):
--   "<when_to_use> | <constraints> | <example>"
-- =============================================================================

CREATE TABLE IF NOT EXISTS validation_rules (
    id                UUID                PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id        TEXT                NOT NULL,
    project_name      TEXT                NOT NULL,
    title             TEXT                NOT NULL,
    content           TEXT                NOT NULL,
    summary           TEXT                NOT NULL,
    embedding         VECTOR(768),
    tags              TEXT[]              NOT NULL DEFAULT '{}',
    created_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    updated_at        TIMESTAMPTZ         NOT NULL DEFAULT now(),
    created_by        TEXT                NOT NULL,
    validation_status validation_status_t NOT NULL DEFAULT 'pending',
    confidence_score  NUMERIC(3,2)        CHECK (confidence_score BETWEEN 0 AND 1),
    validation_method validation_method_t,
    usage_count       INT                 NOT NULL DEFAULT 0,
    -- rule-specific fields
    rule_type         TEXT,               -- e.g. 'coverage', 'arch', 'schema', 'security'
    severity          TEXT                CHECK (severity IN ('error', 'warning', 'info'))
);

CREATE INDEX IF NOT EXISTS idx_val_rules_project    ON validation_rules (project_id);
CREATE INDEX IF NOT EXISTS idx_val_rules_tags       ON validation_rules USING GIN (tags);
CREATE INDEX IF NOT EXISTS idx_val_rules_status     ON validation_rules (validation_status);
CREATE INDEX IF NOT EXISTS idx_val_rules_rule_type  ON validation_rules (rule_type);
CREATE INDEX IF NOT EXISTS idx_val_rules_embedding  ON validation_rules USING hnsw (embedding vector_cosine_ops);

-- =============================================================================
-- TRIGGER: auto-update updated_at on row modification
-- Applied to all 5 tables.
-- =============================================================================

CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE
    t TEXT;
BEGIN
    FOREACH t IN ARRAY ARRAY[
        'architecture_decisions',
        'implementation_patterns',
        'issue_resolution',
        'anti_patterns',
        'validation_rules'
    ] LOOP
        EXECUTE format(
            'DROP TRIGGER IF EXISTS trg_set_updated_at ON %I;
             CREATE TRIGGER trg_set_updated_at
             BEFORE UPDATE ON %I
             FOR EACH ROW EXECUTE FUNCTION set_updated_at();',
            t, t
        );
    END LOOP;
END $$;
