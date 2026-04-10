# User Guide — Development Team Operating System

This guide covers two things:
1. **Workflow diagrams** — what happens at each stage, which agent does what, and what skills are used
2. **First-project setup** — how to configure credentials, adapt the template, and start giving prompts

---

## Color Key (applies to all diagrams)

| Color | Meaning |
|---|---|
| Gold / thick border | **User gate** — you must take action here |
| Purple | **PM Agent** — product thinking, BRD, contracts |
| Blue | **Architect Agent** — design, ADRs, architecture review |
| Green | **Builder Agent** — implementation, tests, PR |
| Orange | **Validator Agent** — test execution, quality gates |
| Gray | **Orchestrator** — routing, state machine, SLA |
| Teal | **Memory / Postgres+pgvector** — learning system |
| Dark | **GitHub** — issues, PRs, labels |
| Red | **Blocked / Error** — human intervention required |

---

## Diagram 1: Feature Development — Happy Path (no design phase)

The most common workflow. A task goes from rough idea to deployed code without requiring a new architecture decision.

```mermaid
flowchart TD
    classDef human fill:#f9c74f,stroke:#e63946,color:#000,font-weight:bold
    classDef pm fill:#c77dff,stroke:#7b2d8b,color:#fff
    classDef architect fill:#4361ee,stroke:#3a0ca3,color:#fff
    classDef builder fill:#06d6a0,stroke:#028a6e,color:#000
    classDef validator fill:#f77f00,stroke:#d62828,color:#fff
    classDef orchestrator fill:#8d99ae,stroke:#4a5568,color:#000
    classDef memory fill:#2ec4b6,stroke:#1a9e96,color:#000
    classDef github fill:#24292e,stroke:#111,color:#fff
    classDef gate fill:#f9c74f,stroke:#e63946,color:#000,stroke-width:4px,font-weight:bold
    classDef blocked fill:#e63946,stroke:#b5021a,color:#fff
    classDef done fill:#06d6a0,stroke:#028a6e,color:#000,stroke-width:3px

    U(["👤 You"]):::human

    subgraph PHASE0["Phase 0 — BRD  (outside Orchestrator)"]
        direction TB
        idea[/"Rough idea or goal"/]:::human
        PM_BRD["PM Agent\nskill: create_brd\nmodel: claude-opus-4-6"]:::pm
        G1{{"⭐ GATE 1a\nYou review BRD"}}:::gate
        PM_GC["PM Agent\nskill: generate_contracts\nmodel: claude-sonnet-4-6"]:::pm
        G1b{{"⭐ GATE 1b\nYou confirm contracts"}}:::gate
    end

    subgraph PHASE1["Phase 1 — Intake Gate  (Orchestrator)"]
        direction TB
        GH[("GitHub Issue\nstatus:intake")]:::github
        ORC_INTAKE["Orchestrator\nskill: orchestrate_task\nContract completeness check\nPre-fetch memory → ## Agent Context"]:::orchestrator
        BLOCKED_CONTRACT["status:blocked\nNotify: which fields failed"]:::blocked
        READY["status:ready"]:::orchestrator
    end

    subgraph PHASE3["Phase 3 — Implementation"]
        direction TB
        ORC_BUILD["Orchestrator\nSelects builder from\nbuilder_registry.yml"]:::orchestrator
        BUILD["Builder Agent\nskill: implement_feature\nmodel: per vertical in registry"]:::builder
        PR[("Feature PR draft\nfeat/{issue}-{slug}")]:::github
    end

    subgraph PHASE4["Phase 4 — Automated Validation"]
        direction TB
        VAL["Validator Agent\nskills: run_test_suite\nvalidate_output\n(+validate_data_schema if label set)"]:::validator
        REPORT[("Validation report\non PR comment")]:::github
        QA_HOLD["status:qa-hold\nNotify you"]:::blocked
        STATUS_APPR["status:approved\nNotify you"]:::orchestrator
    end

    subgraph PHASE5["Phase 5 — Your Review"]
        direction TB
        G3{{"⭐ GATE 3\nYou review PR\n+ validator report"}}:::gate
        CCR["Orchestrator\nskill: create_change_request\nSub-task → status:intake"]:::orchestrator
    end

    subgraph PHASE6["Phase 6 — Merge & Deploy"]
        direction TB
        MERGE["You merge PR to main\nCI/CD runs"]:::human
        SMOKE["Validator Agent\nSmoke tests"]:::validator
        ROLLBACK["Rollback triggered\nIncident issue created"]:::blocked
        DONE(["status:done\nIssue closed ✓"]):::done
    end

    subgraph PHASE7["Phase 7 — Learning Capture (async)"]
        direction TB
        LEARN["Orchestrator\nskill: store_learning\nComputes quality score"]:::orchestrator
        DB[("Postgres + pgvector\nimplementation_patterns\narchitecture_decisions")]:::memory
    end

    U --> idea
    idea --> PM_BRD
    PM_BRD --> G1
    G1 -->|Feedback| PM_BRD
    G1 -->|Approved| PM_GC
    PM_GC --> G1b
    G1b -->|Revise| PM_GC
    G1b -->|Confirmed| GH

    GH --> ORC_INTAKE
    ORC_INTAKE -->|Incomplete contract| BLOCKED_CONTRACT
    BLOCKED_CONTRACT -->|You fix + resubmit| GH
    ORC_INTAKE -->|Complete, no needs-design| READY

    READY --> ORC_BUILD
    ORC_BUILD --> BUILD
    BUILD -->|Ambiguity| BLOCKED_CONTRACT
    BUILD --> PR

    PR --> VAL
    VAL --> REPORT
    REPORT -->|Blocking failure| QA_HOLD
    QA_HOLD -->|You triage| ORC_BUILD
    REPORT -->|All pass| STATUS_APPR

    STATUS_APPR --> G3
    G3 -->|Request changes| CCR
    CCR -->|New sub-task| GH
    G3 -->|Merge| MERGE

    MERGE --> SMOKE
    SMOKE -->|Fail| ROLLBACK
    SMOKE -->|Pass| DONE

    DONE --> LEARN
    LEARN --> DB
```

---

## Diagram 2: Feature with Architecture Design Phase

When a task has the `needs-design` label, the Architect Agent runs before implementation. This adds Gate 2 (ADR approval).

```mermaid
flowchart TD
    classDef human fill:#f9c74f,stroke:#e63946,color:#000,font-weight:bold
    classDef pm fill:#c77dff,stroke:#7b2d8b,color:#fff
    classDef architect fill:#4361ee,stroke:#3a0ca3,color:#fff
    classDef builder fill:#06d6a0,stroke:#028a6e,color:#000
    classDef validator fill:#f77f00,stroke:#d62828,color:#fff
    classDef orchestrator fill:#8d99ae,stroke:#4a5568,color:#000
    classDef memory fill:#2ec4b6,stroke:#1a9e96,color:#000
    classDef github fill:#24292e,stroke:#111,color:#fff
    classDef gate fill:#f9c74f,stroke:#e63946,color:#000,stroke-width:4px,font-weight:bold
    classDef blocked fill:#e63946,stroke:#b5021a,color:#fff

    GH[("GitHub Issue\nstatus:intake\nlabel: needs-design")]:::github
    ORC_INTAKE["Orchestrator\nContract complete?\nPre-fetch memory from\narchitecture_decisions"]:::orchestrator
    STATUS_DESIGN["status:design"]:::orchestrator

    subgraph DESIGN["Phase 2 — Design  (Architect Agent)"]
        direction TB
        MEM[("Postgres + pgvector\nretrieves: architecture_decisions\nimplementation_patterns\ntop_k: 3 each")]:::memory
        ARCH["Architect Agent\nskill: design_system\nmodel: claude-opus-4-6\n\n• 2–3 design options\n• Recommended approach\n• Draft ADR\n• Constraints to add to contract"]:::architect
        ADR_PR[("ADR PR\ndocs/adr/ADR-NNN.md")]:::github
        G2{{"⭐ GATE 2\nYou review ADR PR\nMerge = approval"}}:::gate
        ARCH_REV["Architect Agent\nRevises ADR\nbased on your feedback"]:::architect
    end

    ORC_CONSTRAINTS["Orchestrator\nAppends ADR constraints\nto GitHub Issue contract\nRemoves needs-design label"]:::orchestrator
    READY["status:ready\n→ proceed to\nPhase 3 (Builder)"]:::orchestrator
    LEARN_ADR["Orchestrator\nskill: store_learning\ntable: architecture_decisions\nStores ADR decision + rationale"]:::memory

    GH --> ORC_INTAKE
    ORC_INTAKE --> STATUS_DESIGN
    STATUS_DESIGN --> MEM
    MEM --> ARCH
    ARCH --> ADR_PR
    ADR_PR --> G2
    G2 -->|Feedback on PR| ARCH_REV
    ARCH_REV --> ADR_PR
    G2 -->|You merge ADR PR| ORC_CONSTRAINTS
    ORC_CONSTRAINTS --> READY
    ORC_CONSTRAINTS --> LEARN_ADR
```

---

## Diagram 3: Validation Failure & Change Request Loop

What happens when the Validator Agent finds blocking issues, or when you request changes after reviewing a PR.

```mermaid
flowchart TD
    classDef human fill:#f9c74f,stroke:#e63946,color:#000,font-weight:bold
    classDef pm fill:#c77dff,stroke:#7b2d8b,color:#fff
    classDef builder fill:#06d6a0,stroke:#028a6e,color:#000
    classDef validator fill:#f77f00,stroke:#d62828,color:#fff
    classDef orchestrator fill:#8d99ae,stroke:#4a5568,color:#000
    classDef memory fill:#2ec4b6,stroke:#1a9e96,color:#000
    classDef github fill:#24292e,stroke:#111,color:#fff
    classDef gate fill:#f9c74f,stroke:#e63946,color:#000,stroke-width:4px,font-weight:bold
    classDef blocked fill:#e63946,stroke:#b5021a,color:#fff

    PR[("Feature PR\nstatus:review")]:::github

    subgraph VAL_RUN["Validator Agent Execution"]
        direction TB
        VAL1["run_test_suite\nUnit + integration tests\nLint / type check"]:::validator
        VAL2["validate_output\nAcceptance criteria check\n(GIVEN/WHEN/THEN)"]:::validator
        VAL3["validate_data_schema\n(only if data-validation label)"]:::validator
        REPORT[("Structured report on PR\nPASS / FAIL / NEEDS_HUMAN_REVIEW\nper criterion")]:::github
    end

    BLOCK_Q{Blocking\nfailures?}
    QA_HOLD["status:qa-hold\nReport posted to PR\nYou notified"]:::blocked
    HUMAN_Q{needs_human_review\nchecklist items?}
    CHECKLIST[("GitHub checklist\non PR comment\n☐ Criterion #N: reason\nYou check off each item")]:::github
    APPROVED["status:approved\nYou notified"]:::orchestrator

    G3{{"⭐ GATE 3\nYou review PR"}}:::gate

    subgraph FIX_LOOP["Path A — You request changes"]
        direction TB
        YOUR_COMMENT["You comment on PR\n'Change X because Y'"]:::human
        CCR["Orchestrator\nskill: create_change_request\n\nParses your comment\nBuilds minimal sub-task contract\nSets size: XS or S"]:::orchestrator
        SUB_ISSUE[("New GitHub sub-issue\nstatus:intake\nLinks to parent PR")]:::github
    end

    subgraph RETRY_LOOP["Path B — Validator blocks, Builder retries"]
        direction TB
        BUILD_FIX["Builder Agent\nskill: implement_feature\nFixes failing criteria only\nRetry count tracked in\n<!-- orchestrator-state -->"]:::builder
        RETRY_CHECK{Retry count\n>= 3?}
        HARD_BLOCK["status:blocked\nYou triaged manually"]:::blocked
    end

    MERGE(["You merge PR ✓"]):::human

    PR --> VAL1
    PR --> VAL2
    PR --> VAL3
    VAL1 --> REPORT
    VAL2 --> REPORT
    VAL3 --> REPORT

    REPORT --> BLOCK_Q
    BLOCK_Q -->|Yes| QA_HOLD
    BLOCK_Q -->|No| HUMAN_Q
    HUMAN_Q -->|Yes| CHECKLIST
    CHECKLIST -->|You check all off| APPROVED
    HUMAN_Q -->|No| APPROVED

    QA_HOLD --> RETRY_CHECK
    RETRY_CHECK -->|count < 3| BUILD_FIX
    BUILD_FIX --> PR
    RETRY_CHECK -->|count >= 3| HARD_BLOCK

    APPROVED --> G3
    G3 -->|Request changes| YOUR_COMMENT
    YOUR_COMMENT --> CCR
    CCR --> SUB_ISSUE
    SUB_ISSUE -.->|"Re-enters workflow\nat Phase 1"| PR
    G3 -->|Approve & merge| MERGE
```

---

## Diagram 4: Post-Merge Incident & Rollback

What happens when smoke tests fail after merge, or a production incident is detected.

```mermaid
flowchart TD
    classDef human fill:#f9c74f,stroke:#e63946,color:#000,font-weight:bold
    classDef builder fill:#06d6a0,stroke:#028a6e,color:#000
    classDef validator fill:#f77f00,stroke:#d62828,color:#fff
    classDef orchestrator fill:#8d99ae,stroke:#4a5568,color:#000
    classDef memory fill:#2ec4b6,stroke:#1a9e96,color:#000
    classDef github fill:#24292e,stroke:#111,color:#fff
    classDef blocked fill:#e63946,stroke:#b5021a,color:#fff
    classDef done fill:#06d6a0,stroke:#028a6e,color:#000,stroke-width:3px

    MERGE["PR merged to main\nCI/CD runs"]:::human

    subgraph SMOKE["Smoke Test Phase"]
        direction TB
        SMOKE_VAL["Validator Agent\nrun_test_suite\n(smoke test mode)\nmax: 300 seconds"]:::validator
        SMOKE_PASS{Pass?}
    end

    DEPLOY(["Deployment confirmed ✓\nstatus:done"]):::done
    CAPTURE["Orchestrator\nstore_learning\nComputes quality score\n→ implementation_patterns"]:::memory

    subgraph INCIDENT["Incident Path"]
        direction TB
        ROLLBACK["Rollback triggered\n(feature flag off or revert)"]:::blocked
        AUTO_ISSUE[("Incident GitHub Issue\nautocreated\nstatus:intake\nlabel: incident")]:::github
        YOU_TRIAGE["You triage incident issue\nFill in root_cause field"]:::human
        IR_STORE["Orchestrator\nstore_learning\ntable: issue_resolution\nroot_cause: null initially\nconfidence_score: 0.5"]:::memory
        BUILD_FIX["Builder Agent\nFix implementation\nNew PR"]:::builder
        COMPLETE_SQL["Orchestrator\ncomplete_incident_record()\nFills root_cause + resolution\n(only allowed mutation)"]:::memory
    end

    subgraph ANTI_PATTERN["If same failure_type recurs 2+ times"]
        direction TB
        WEEKLY_AUDIT["Orchestrator\nWeekly SQL audit\nGROUP BY failure_type\nHAVING COUNT >= 2"]:::orchestrator
        AP_STORE["Orchestrator\nstore_learning\ntable: anti_patterns\nPromotes pattern automatically"]:::memory
    end

    MERGE --> SMOKE_VAL
    SMOKE_VAL --> SMOKE_PASS
    SMOKE_PASS -->|Pass| DEPLOY
    DEPLOY --> CAPTURE

    SMOKE_PASS -->|Fail| ROLLBACK
    ROLLBACK --> AUTO_ISSUE
    AUTO_ISSUE --> YOU_TRIAGE
    AUTO_ISSUE --> IR_STORE
    YOU_TRIAGE --> BUILD_FIX
    BUILD_FIX -->|New PR| MERGE
    BUILD_FIX --> COMPLETE_SQL

    IR_STORE -.-> WEEKLY_AUDIT
    WEEKLY_AUDIT --> AP_STORE
```

---

## Diagram 5: Memory — Store & Retrieve Lifecycle

How the system learns from completed work and makes that knowledge available to future agents.

```mermaid
flowchart LR
    classDef orchestrator fill:#8d99ae,stroke:#4a5568,color:#000
    classDef memory fill:#2ec4b6,stroke:#1a9e96,color:#000
    classDef pm fill:#c77dff,stroke:#7b2d8b,color:#fff
    classDef architect fill:#4361ee,stroke:#3a0ca3,color:#fff
    classDef builder fill:#06d6a0,stroke:#028a6e,color:#000
    classDef validator fill:#f77f00,stroke:#d62828,color:#fff
    classDef github fill:#24292e,stroke:#111,color:#fff

    subgraph STORE["WRITE PATH — after issue closes"]
        direction TB
        QS["Orchestrator computes\nquality_score\n0.4×criteria + 0.2×coverage\n+0.2×arch + 0.2×SLA\n÷ active_denominator"]:::orchestrator
        GATE_Q{quality_score?}
        REJECT["Rejected\nnot stored"]
        DUP["check_duplicate()\nsimilarity > 0.90?"]:::memory
        MERGE_REC["Increment usage_count\non existing record"]:::memory
        INSERT["INSERT into table\nvalidation_status: approved\nembedding: text-embedding-004\non summary field only"]:::memory
    end

    subgraph TABLES["Postgres + pgvector Tables"]
        direction TB
        T1[("architecture_decisions\n→ Architect Agent reads\n→ PM Agent reads")]:::memory
        T2[("implementation_patterns\n→ Builder Agent reads")]:::memory
        T3[("issue_resolution\n→ Validator Agent reads")]:::memory
        T4[("anti_patterns\n→ Validator Agent reads")]:::memory
        T5[("validation_rules\n→ Validator Agent reads")]:::memory
    end

    subgraph RETRIEVE["READ PATH — agent needs context"]
        direction TB
        QUERY["Agent calls retrieve_memory\nmemory_type + project_id\ntop_k ≤ 5"]:::architect
        VEC["search_memory() SQL\nStep 1: vector search top 20\nStep 2: re-rank\n  score = similarity\n  × recency_weight\n  × usage_weight\n  × confidence_score\nStep 3: return top_k"]:::memory
        OUT["structured_summary JSON\n{pattern, when_to_use,\nconstraints, example,\nconfidence}"]:::memory
        USAGE["increment_usage()\nupdates usage_count"]:::memory
    end

    subgraph PREFETCH["PROACTIVE PRE-FETCH — at task intake"]
        direction TB
        ORCH_PF["Orchestrator\nOn new status:intake issue\nCalls search_memory()\nbased on issue labels"]:::orchestrator
        INJECT[("Appends results to\nGitHub issue body\n## Agent Context section\nAgents read from issue,\nnot from DB")]:::github
    end

    QS --> GATE_Q
    GATE_Q -->|"< 0.5"| REJECT
    GATE_Q -->|">= 0.5"| DUP
    DUP -->|"Duplicate found"| MERGE_REC
    DUP -->|"No duplicate"| INSERT
    INSERT --> TABLES

    TABLES --> VEC
    QUERY --> VEC
    VEC --> OUT
    OUT --> USAGE

    TABLES --> ORCH_PF
    ORCH_PF --> INJECT
```

---

## Diagram 6: Monthly Architecture Drift Detection

A scheduled maintenance operation that keeps ADRs and implementation patterns in sync.

```mermaid
flowchart TD
    classDef architect fill:#4361ee,stroke:#3a0ca3,color:#fff
    classDef orchestrator fill:#8d99ae,stroke:#4a5568,color:#000
    classDef memory fill:#2ec4b6,stroke:#1a9e96,color:#000
    classDef github fill:#24292e,stroke:#111,color:#fff
    classDef human fill:#f9c74f,stroke:#e63946,color:#000,font-weight:bold
    classDef blocked fill:#e63946,stroke:#b5021a,color:#fff

    CRON["Scheduled trigger\n1st of each month 09:00 UTC\ndrift_audit_schedule in agent-config.yml"]:::orchestrator

    subgraph AUDIT["Architect Agent — detect_architecture_drift skill"]
        direction TB
        LOAD_ADR["Load all accepted ADRs\nfrom docs/adr/\nExtract decisions only"]:::architect
        RETRIEVE["retrieve_memory\ntable: implementation_patterns\ntags from ADR domains\ntop_k: 3 per ADR"]:::memory
        DETECT["Compare ADR constraints\nvs stored patterns\nFind contradictions"]:::architect
        CHECK_SUP["Check superseded ADRs\nin architecture_decisions\nFlag stale patterns"]:::architect
        REPORT["Drift report\n• Contradictions found\n• Superseded patterns\n• Staleness flags\n(records > 180 days old)"]:::architect
    end

    DRIFT_Q{drift_count > 5?}
    HARD_STOP["Hard stop\nNotify you immediately\nDo not file issue\nManual review required"]:::blocked

    ISSUE[("GitHub Issue\nstatus:intake\nlabel: arch-drift-report\nReport attached")]:::github
    YOU_REVIEW["You review report\nDecide: update ADR?\nupdate patterns?\nor accept drift?"]:::human

    CRON --> LOAD_ADR
    LOAD_ADR --> RETRIEVE
    RETRIEVE --> DETECT
    DETECT --> CHECK_SUP
    CHECK_SUP --> REPORT
    REPORT --> DRIFT_Q
    DRIFT_Q -->|"drift_count > 5"| HARD_STOP
    DRIFT_Q -->|"drift_count <= 5"| ISSUE
    ISSUE --> YOU_REVIEW
```

---

## Setup Guide: Your First Project

### Prerequisites

Before you copy this template into a project, you need:

**1. GitHub**
- A GitHub repository (private or public)
- Branch protection on `main`:
  - Require PR reviews before merging
  - Require status checks: `validator-agent-report`
  - Prevent force pushes
- GitHub Actions enabled

**2. Postgres with pgvector**
- Any hosted Postgres (Railway, Supabase, Neon, AWS RDS, or self-hosted)
- The `pgvector` extension installed:
  ```sql
  CREATE EXTENSION IF NOT EXISTS vector;
  ```
- Run the migration: `db/migrations/001_memory_schema.sql`
- Run the functions: `db/functions/memory_functions.sql`

**3. Claude Code CLI**
- Install: `npm install -g @anthropic-ai/claude-code`
- Authenticate once locally: `claude auth login` (uses your Claude subscription quota — no per-token API billing)
- For CI/GitHub Actions, use `ANTHROPIC_API_KEY` (standard API key) **or** export your session token — see [CLI Authentication](#cli-authentication) below
- All agents (PM, Architect, Builder, Validator, Orchestrator) are invoked via `claude -p` — no separate SDK needed
- Embeddings for memory: generated via `text-embedding-004` (Gemini) using `GOOGLE_API_KEY` — set this in `.env` and GitHub Actions secrets

---

### CLI Authentication

**Never put secrets in files.** Every file in this template is committed to the repo.

#### Local use (interactive)

Run once after installing the CLI:

```bash
claude auth login
# Opens browser — log in with your Claude account
# Credentials saved to ~/.claude/credentials.json
# All subsequent `claude` calls use your subscription quota, not API billing
```

#### CI use (GitHub Actions)

Two options — pick one:

**Option A — API key (simplest, standard billing):**
```bash
# GitHub Actions secret: ANTHROPIC_API_KEY
export ANTHROPIC_API_KEY=${{ secrets.ANTHROPIC_API_KEY }}
```

**Option B — Session token (uses subscription quota, no per-token charge):**
```bash
# 1. On your local machine after `claude auth login`:
cat ~/.claude/credentials.json
# Copy the sessionKey value

# 2. Add it as a GitHub Actions secret: CLAUDE_SESSION_KEY

# 3. In the workflow, set:
export ANTHROPIC_API_KEY=""
export CLAUDE_SESSION_KEY=${{ secrets.CLAUDE_SESSION_KEY }}
```

#### All secrets needed

See `.env.example` for the full documented list. The required ones for CI:

| GitHub Actions secret | What it is | Required? |
|---|---|---|
| `ANTHROPIC_API_KEY` | Claude CLI auth — API billing (CI only; not needed locally) | One of these two |
| `CLAUDE_SESSION_KEY` | Claude CLI auth — subscription quota (CI only; not needed locally) | One of these two |
| `DATABASE_URL` | Postgres + pgvector connection string | Yes |
| `GOOGLE_API_KEY` | Embeddings (`text-embedding-004`) | Yes (for memory writes) |
| `PROJECT_ID` | Memory scoping slug (e.g. `acme-api`) | Yes |
| `PROJECT_NAME` | Human-readable project name | Yes |
| `GITHUB_TOKEN` | Auto-provided by GitHub Actions | Auto — do not add |

**In GitHub Actions**, add all non-auto secrets under `Settings → Secrets and variables → Actions`.

**Locally**, fill in `.env` (already in `.gitignore` — never commit it):
```bash
# Copy the example and fill in values
cp .env.example .env
# Then edit .env with your actual credentials
```

---

### Step-by-Step First Project Setup

#### Step 1 — Copy the template

```bash
# Copy the entire template directory into your project repo
cp -r /path/to/development_ai_agents_templates/. /path/to/your-project/

# Or keep it as a separate directory and reference it from your project's CLAUDE.md
```

#### Step 2 — Fill in `CLAUDE.md` (most important step)

Open `CLAUDE.md` and complete every section. This is the file every agent reads before doing anything. Skipping it will cause agents to make wrong assumptions about your project.

Key sections to fill in:
```markdown
## [YOUR PROJECT NAME] — Agent Instructions

### Repository Purpose
# 2-3 sentences: what does this system do, who uses it

### Technology Stack
- Language: python / typescript / go
- Framework: fastapi / express / django
- Database: postgres (+ pgvector)
- Cache: redis (if any)
- Deployment target: AWS ECS / GCP Cloud Run / k8s

### How to Run
make install
make test
make lint
make run
make migrate

### Project Structure Notes
# Describe where key code lives: src/api/, src/data/, etc.

### Key Conventions
- How you name things (snake_case, kebab-case)
- Where new features go
- Import patterns

### What NOT to Change
- Files that are off-limits to Builder Agent
- Auth modules, core configuration, etc.
```

#### Step 3 — Configure `.team/builder_registry.yml`

Replace the example verticals with your actual code areas:

```yaml
builders:
  api-layer:                          # rename to match your actual vertical name
    model: claude-sonnet-4-6          # model passed as --model to `claude` CLI
    language: python
    framework: fastapi
    context_files:
      - docs/api/openapi.yml          # files the builder reads before starting
      - CLAUDE.md
    constraints:
      - Must not break existing API contracts
      - All new endpoints documented in openapi.yml first
    notes: >
      Primary API vertical. Route all /v1/ endpoint changes here.
```

Add one entry per vertical. Every vertical you list in `.team/verticals.yml` must have a matching entry here.

#### Step 4 — Configure `.team/verticals.yml`

Map your source directories to vertical names:

```yaml
verticals:
  - name: api-layer
    paths:
      - src/api/
      - docs/api/
    owner_role: your-github-handle
    backup_role: null
```

#### Step 5 — Set up the Orchestrator as a GitHub Action

Create `.github/workflows/orchestrator.yml` in your project repo:

```yaml
name: Orchestrator

on:
  issues:
    types: [labeled, unlabeled]
  pull_request:
    types: [opened, closed, synchronize]
  issue_comment:
    types: [created]
  schedule:
    - cron: "0 9 1 * *"   # monthly drift audit — matches agent-config.yml

jobs:
  orchestrate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Install Claude Code CLI
        run: npm install -g @anthropic-ai/claude-code

      - name: Build event context
        id: ctx
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        run: |
          EVENT="${{ github.event_name }}"
          ISSUE_NUMBER="${{ github.event.issue.number || github.event.pull_request.number }}"
          LABEL="${{ github.event.label.name }}"
          ACTOR="${{ github.actor }}"

          # Fetch full issue body and current labels from GitHub
          if [ -n "$ISSUE_NUMBER" ]; then
            ISSUE_BODY=$(gh issue view "$ISSUE_NUMBER" --json body -q '.body' 2>/dev/null || echo "")
            LABELS=$(gh issue view "$ISSUE_NUMBER" --json labels -q '[.labels[].name] | join(",")' 2>/dev/null || echo "")
          fi

          # Write context to a temp file (avoids shell escaping issues)
          cat > /tmp/orchestrator-context.txt <<EOF
          Event type: ${EVENT}
          Issue number: ${ISSUE_NUMBER}
          Label changed: ${LABEL}
          Actor: ${ACTOR}
          Current labels: ${LABELS}

          Issue body:
          ${ISSUE_BODY}

          Builder registry:
          $(cat .team/builder_registry.yml)

          SLA config:
          $(cat .team/sla.yml)
          EOF

      - name: Load environment
        run: |
          # In CI, secrets are injected via GitHub Actions secrets (not .env file).
          # This step reconstructs the expected env vars from repo secrets.
          echo "ANTHROPIC_API_KEY=${{ secrets.ANTHROPIC_API_KEY }}" >> $GITHUB_ENV
          echo "CLAUDE_SESSION_KEY=${{ secrets.CLAUDE_SESSION_KEY }}" >> $GITHUB_ENV
          echo "DATABASE_URL=${{ secrets.DATABASE_URL }}" >> $GITHUB_ENV
          echo "GOOGLE_API_KEY=${{ secrets.GOOGLE_API_KEY }}" >> $GITHUB_ENV
          echo "PROJECT_ID=${{ secrets.PROJECT_ID }}" >> $GITHUB_ENV
          echo "PROJECT_NAME=${{ secrets.PROJECT_NAME }}" >> $GITHUB_ENV
          # Model overrides (optional — falls back to agent-config.yml defaults)
          echo "CLAUDE_MODEL_ORCHESTRATOR=${{ secrets.CLAUDE_MODEL_ORCHESTRATOR }}" >> $GITHUB_ENV

      - name: Run Orchestrator Agent
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        run: |
          # agents/ORCHESTRATOR_AGENT.md is the system prompt.
          # The model is read from CLAUDE_MODEL_ORCHESTRATOR env var, falling back to agent-config.yml.
          MODEL="${CLAUDE_MODEL_ORCHESTRATOR:-claude-haiku-4-5-20251001}"

          claude \
            --model "$MODEL" \
            --system-prompt agents/ORCHESTRATOR_AGENT.md \
            --output-format json \
            -p "$(cat /tmp/orchestrator-context.txt)" \
            > /tmp/orchestrator-output.json

          # Parse next action from structured output and execute it
          # (label changes, agent invocations, notifications)
          bash .github/scripts/apply-orchestrator-output.sh /tmp/orchestrator-output.json
```

**Invoking other agents from the Orchestrator output script** (`.github/scripts/apply-orchestrator-output.sh`):

```bash
#!/usr/bin/env bash
# apply-orchestrator-output.sh — reads Orchestrator JSON, dispatches agent CLI calls
# Env vars required: PROJECT_ID, PROJECT_NAME, and model vars from .env / GitHub secrets

OUTPUT_FILE="$1"
NEXT_ACTION=$(jq -r '.next_action' "$OUTPUT_FILE")
ISSUE_NUMBER=$(jq -r '.issue_number' "$OUTPUT_FILE")

# Model selection — fall back to agent-config.yml defaults if env vars not set
MODEL_ARCHITECT="${CLAUDE_MODEL_ARCHITECT:-claude-opus-4-6}"
MODEL_VALIDATOR="${CLAUDE_MODEL_VALIDATOR:-claude-haiku-4-5-20251001}"

case "$NEXT_ACTION" in

  invoke_architect)
    TASK_CONTEXT=$(gh issue view "$ISSUE_NUMBER" --json body -q '.body')
    claude \
      --model "$MODEL_ARCHITECT" \
      --system-prompt agents/ARCHITECT_AGENT.md \
      --output-format json \
      -p "Project: ${PROJECT_NAME} (${PROJECT_ID})

Task contract:
${TASK_CONTEXT}

Additional instructions:
$(jq -r '.agent_instructions // ""' "$OUTPUT_FILE")" \
      > /tmp/architect-output.json

    bash .github/scripts/post-adr-pr.sh /tmp/architect-output.json "$ISSUE_NUMBER"
    ;;

  invoke_builder)
    VERTICAL=$(jq -r '.vertical' "$OUTPUT_FILE")
    # Use per-vertical model from builder_registry.yml, fall back to env/default
    MODEL_BUILDER=$(yq ".builders.${VERTICAL}.model" .team/builder_registry.yml)
    MODEL_BUILDER="${MODEL_BUILDER:-${CLAUDE_MODEL_BUILDER:-claude-sonnet-4-6}}"
    TASK_CONTEXT=$(gh issue view "$ISSUE_NUMBER" --json body -q '.body')

    claude \
      --model "$MODEL_BUILDER" \
      --system-prompt agents/BUILDER_AGENT.md \
      --output-format json \
      -p "Project: ${PROJECT_NAME} (${PROJECT_ID})
Vertical: ${VERTICAL}

Task contract:
${TASK_CONTEXT}

Vertical constraints:
$(yq ".builders.${VERTICAL}.constraints[]" .team/builder_registry.yml | sed 's/^/- /')" \
      > /tmp/builder-output.json

    bash .github/scripts/create-feature-pr.sh /tmp/builder-output.json "$ISSUE_NUMBER"
    ;;

  invoke_validator)
    PR_NUMBER=$(jq -r '.pr_number' "$OUTPUT_FILE")
    PR_DIFF=$(gh pr diff "$PR_NUMBER")
    ACCEPTANCE_CRITERIA=$(gh issue view "$ISSUE_NUMBER" --json body \
      -q '.body' | grep -A50 "### Acceptance Criteria")

    claude \
      --model "$MODEL_VALIDATOR" \
      --system-prompt agents/VALIDATOR_AGENT.md \
      --output-format json \
      -p "Project: ${PROJECT_NAME} (${PROJECT_ID})
PR number: ${PR_NUMBER}
Issue number: ${ISSUE_NUMBER}

Acceptance criteria:
${ACCEPTANCE_CRITERIA}

PR diff:
${PR_DIFF}" \
      > /tmp/validator-output.json

    bash .github/scripts/post-validation-report.sh /tmp/validator-output.json "$PR_NUMBER"
    ;;

  notify_user)
    MESSAGE=$(jq -r '.message' "$OUTPUT_FILE")
    gh issue comment "$ISSUE_NUMBER" --body "$MESSAGE"
    ;;

  set_label)
    NEW_LABEL=$(jq -r '.label' "$OUTPUT_FILE")
    REMOVE_LABEL=$(jq -r '.remove_label // ""' "$OUTPUT_FILE")
    [ -n "$REMOVE_LABEL" ] && gh issue edit "$ISSUE_NUMBER" --remove-label "$REMOVE_LABEL"
    gh issue edit "$ISSUE_NUMBER" --add-label "$NEW_LABEL"
    ;;

esac
```

#### Step 6 — Create the GitHub Issue label set

The Orchestrator uses these labels for state management. Create them in your repo under `Settings → Labels`:

| Label | Color | Purpose |
|---|---|---|
| `status:intake` | `#0075ca` | New issue, awaiting intake gate |
| `status:design` | `#6f42c1` | Architect Agent designing |
| `status:ready` | `#0e8a16` | Approved for implementation |
| `status:building` | `#fbca04` | Builder Agent active |
| `status:review` | `#e4e669` | PR open, Validator running |
| `status:validating` | `#e4e669` | Validator Agent running |
| `status:approved` | `#0e8a16` | Awaiting your PR approval |
| `status:done` | `#24292e` | Deployed and closed |
| `status:blocked` | `#ee0701` | Waiting on human input |
| `status:qa-hold` | `#ee0701` | Validator failed — blocking issues |
| `needs-design` | `#6f42c1` | Trigger for design phase |
| `arch-review` | `#4361ee` | Trigger for architecture review on PR |
| `data-validation` | `#2ec4b6` | Trigger for schema validation |
| `incident` | `#ee0701` | Auto-created incident issue |
| `db-change` | `#fbca04` | Requires rollback plan |
| `api-change` | `#fbca04` | Requires rollback plan |
| `infra-change` | `#fbca04` | Requires rollback plan |
| `brd:approved` | `#0e8a16` | You set this to approve a BRD |

#### Step 7 — Run the database migrations

```bash
# Load DATABASE_URL from .env
source .env

psql "$DATABASE_URL" < db/migrations/001_memory_schema.sql
psql "$DATABASE_URL" < db/functions/memory_functions.sql
```

Verify setup:
```sql
-- Should show 5 tables
SELECT table_name FROM information_schema.tables
WHERE table_schema = 'public'
  AND table_name IN (
    'architecture_decisions', 'implementation_patterns',
    'issue_resolution', 'anti_patterns', 'validation_rules'
  );

-- Should show 5 functions
SELECT routine_name FROM information_schema.routines
WHERE routine_schema = 'public'
  AND routine_name IN (
    'search_memory', 'check_duplicate', 'increment_usage',
    'compute_final_score', 'complete_incident_record'
  );
```

---

### How to Give Prompts to the System

The system has two ways to start work:

#### Option A — You have a vague idea (use PM Agent interactively)

PM Agent is the only agent you invoke directly. Run it in your project directory:

```bash
cd /path/to/your-project
claude --model claude-opus-4-6 --system-prompt agents/PM_AGENT.md
```

This opens an interactive session. Type your idea:

```
I want to add rate limiting to our API endpoints.

Context: We had an incident last week where a misconfigured client flooded the ingest
endpoint. We need to bound the impact of similar events. Redis is already provisioned.

Constraints I already know about: Must not block requests if Redis goes down (fail-open).

Please create a BRD for this and break it into task contracts.
```

The agent will ask up to 3 clarifying questions, produce a BRD for your review, and after your approval generate and submit GitHub Issues.

**Non-interactive one-shot** (if your idea is well-defined):
```bash
claude \
  --model claude-opus-4-6 \
  --system-prompt agents/PM_AGENT.md \
  -p "I want to add rate limiting to our API endpoints. Context: recent flood incident. Constraints: fail-open on Redis unavailability. Please create a BRD and task contracts."
```

#### Option B — You know exactly what you want (write a Task Contract directly)

Copy `contracts/ISSUE_CONTRACT.md`, fill it out, and create a GitHub Issue with label `status:intake`. The Orchestrator will validate it automatically.

Use this when:
- The task is small and clearly defined
- You don't need the PM Agent to do product thinking
- You're correcting a previous task or making a quick fix

```bash
# Create the issue with the right label
gh issue create \
  --title "feat: add rate limiting to /v1/ingest" \
  --body "$(cat my-task-contract.md)" \
  --label "status:intake"
```

**Tip:** If the Orchestrator blocks your issue with "contract incomplete," it will tell you exactly which fields are missing or malformed. Fix those fields and re-apply the `status:intake` label.

#### Option C — You need an architecture decision first (use Architect Agent directly)

```bash
claude \
  --model claude-opus-4-6 \
  --system-prompt agents/ARCHITECT_AGENT.md \
  -p "I'm deciding between approach A (Redis-based rate limiting) vs approach B (in-process token bucket) for our ingest endpoint.

Current state: single-process FastAPI app, Redis already provisioned but not required.
Key constraints: p99 latency must stay under 200ms, must survive Redis outage.

Please analyze tradeoffs and produce a draft ADR if the decision is significant."
```

After you approve the ADR (merge the ADR PR on GitHub), create a Task Contract with the ADR referenced in the Constraints section and without the `needs-design` label.

---

### The Three Gates in Practice

You only need to act at three points. Here's exactly what to do at each one:

#### Gate 1a — BRD Review

The PM Agent posts a BRD. Read it and ask yourself:
- Does this correctly capture what I want to build?
- Are the goals and success metrics right?
- Are there scope items I want to add or remove?

If yes → respond "BRD approved, please generate contracts."
If no → give specific feedback on what's wrong.

#### Gate 1b — Contract Confirmation

The PM Agent lists the Task Contracts it will submit as GitHub Issues. Spot-check:
- Does the breakdown make sense?
- Are dependencies ordered correctly?
- Are any tasks too large (size XL needs decomposition)?

If yes → respond "Confirmed, please submit these issues."

#### Gate 2 — ADR Approval (only for design tasks)

The Architect Agent opens a PR adding a new ADR file. Read the ADR. Ask yourself:
- Does the recommended approach make sense for the product?
- Are the tradeoffs acceptable?
- Are there implications the agent missed?

If yes → merge the ADR PR on GitHub. That's your approval action.
If no → leave review comments on the PR. The Orchestrator re-invokes the Architect Agent automatically.

#### Gate 3 — PR Approval

The Validator Agent posts a report on the PR. Read:
1. The pass/fail summary per acceptance criterion
2. Any `NEEDS_HUMAN_REVIEW` checklist items (check these off manually)
3. The PR diff (go as deep as you want)

If everything looks right → approve and merge the PR on GitHub.
If you want changes → leave a comment on the PR describing what to change. The Orchestrator will automatically parse your comment and create a sub-task.

---

### Common Issues & Fixes

| Problem | Cause | Fix |
|---|---|---|
| Issue stuck in `status:blocked` | Contract incomplete | Read the Orchestrator comment — it lists exactly which fields fail |
| Issue stuck in `status:blocked` | Vertical not in registry | Add the vertical to `.team/builder_registry.yml` |
| Builder Agent escalates with a question | Contract has an ambiguity | Answer the question in a comment; Orchestrator re-invokes builder |
| `status:qa-hold` — tests failing | Builder Agent produced code that doesn't meet criteria | Read the Validator report; if the issue is in the contract, fix the contract; if it's in the code, the retry loop handles it |
| Orchestrator blocks after 3 retries | Persistent failure — retry limit hit | Read the state, fix the root cause manually, then re-apply `status:ready` |
| `search_memory()` returns nothing | No approved records for this project yet | Normal on first use — agents proceed without memory context |
| Architecture drift issue filed | Monthly audit found ADRs and patterns diverging | Review the report, decide whether to update the ADR or the pattern |

---

### Configurable Thresholds Cheatsheet

All thresholds are in `.team/agent-config.yml`. These are the values most likely to need tuning:

| Setting | Default | When to change |
|---|---|---|
| `memory.min_similarity_threshold` | `0.70` | Lower if agents miss relevant patterns; raise if they retrieve noise |
| `memory.dedup_similarity_threshold` | `0.90` | Lower if you get too many near-duplicate records |
| `memory.staleness_days` | `180` | Raise for stable codebases; lower for fast-moving ones |
| `quality_gates.coverage_minimum_new_code` | `80` | Set per project based on risk tolerance |
| `learning.min_quality_score_to_store` | `0.50` | Raise to store only high-confidence patterns |
| `orchestrator.max_retries_per_step` | `3` | Lower to escalate to you faster; raise to give agents more attempts |
| `architect_agent.drift_audit_schedule` | Monthly | Change cron expression to run more/less frequently |
