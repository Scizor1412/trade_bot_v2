# Development Team Operating System

A reusable, production-grade operating model for software and data teams using AI agents.

## What This Is

A strict, opinionated playbook defining how a small development team (humans + AI agents) operates, collaborates, and improves across any software or data project.

This is **not** a framework. It is a **contract** — between roles, agents, and systems.

## What This Is Not

- Not a product spec
- Not a project management tool
- Not a replacement for engineering judgment
- Not a generic "best practices" guide

---

## Directory Structure

```
/
├── README.md                         # This file
├── CLAUDE.md                         # Template agent instructions for each project repo
├── contracts/
│   └── ISSUE_CONTRACT.md             # Section 3: Task contract standard (GitHub Issue template)
├── agents/
│   ├── PM_AGENT.md                   # PM Agent: BRD + Task Contract generation
│   ├── ARCHITECT_AGENT.md            # Architect Agent: design, ADR drafts, arch review
│   ├── BUILDER_AGENT.md              # Builder Agent: implementation (config per vertical)
│   ├── VALIDATOR_AGENT.md            # Validator Agent: test execution, quality gates
│   └── ORCHESTRATOR_AGENT.md         # Orchestrator: routing, state, SLA, builder selection
├── docs/
│   ├── OPERATING_MODEL.md            # Section 1: Roles, responsibilities, interaction model
│   ├── WORKFLOW.md                   # Section 2: End-to-end collaboration workflow
│   ├── REPO_STANDARDS.md             # Section 4: Repository & documentation standards
│   ├── MEMORY_SYSTEM.md              # Section 6: Memory & learning system
│   ├── QUALITY_GATES.md              # Section 7: Validation & quality gates
│   ├── GUARDRAILS.md                 # Section 8: Guardrails & failure modes
│   ├── NON_GOALS.md                  # Section 9: Explicit non-goals
│   ├── adr/
│   │   └── ADR_TEMPLATE.md           # Architecture Decision Record template
│   └── skills/
│       └── AGENT_SKILLS.md           # Section 5: Full agent skill definitions (JSON contracts)
├── workflow/
│   └── ORCHESTRATOR_RULES.md         # State machine + routing rules (Orchestrator reads this)
└── .team/
    ├── agent-config.yml              # Configurable thresholds (similarity, coverage, retries)
    ├── sla.yml                       # SLA hours by task size XS–XL
    ├── verticals.yml                 # Vertical ownership map (engineer → paths)
    └── builder_registry.yml          # Builder Agent selection per vertical (CRITICAL)
```

---

## Quick Reference: Human Roles

| Role | Decision Authority | Execution | Validation |
|---|---|---|---|
| Product Manager | What to build, priority | Issues, specs | Acceptance |
| Architect | How to build, system design | ADRs, reviews | Architecture gate |
| Engineer | How to implement | Code, tests | Unit/integration |
| QA Engineer | What constitutes done | Test suites | All gates |

## Quick Reference: Agents

| Agent | Instructions | Trigger | Output |
|---|---|---|---|
| PM Agent | `agents/PM_AGENT.md` | User gives rough idea | BRD draft, Task Contracts (dependency-ordered) |
| Architect Agent | `agents/ARCHITECT_AGENT.md` | Design phase, ADR needed | Design options, ADR draft, constraints |
| Builder Agent | `agents/BUILDER_AGENT.md` + `builder_registry.yml` | Approved task contract | Working code, tests, PR draft |
| Validator Agent | `agents/VALIDATOR_AGENT.md` | Every PR, post-merge | Structured report, pass/fail per criterion |
| Orchestrator | `agents/ORCHESTRATOR_AGENT.md` | Every state transition | Next action, agent routing, SLA alerts |

## The Three User Gates

There is one human: you. You review at exactly three points:

| Gate | When | Your action |
|---|---|---|
| Gate 1 | After PM Agent produces BRD + contracts | Approve BRD, confirm contract submission |
| Gate 2 | After Architect Agent drafts an ADR | Merge the ADR PR |
| Gate 3 | After Validator Agent passes all checks | Approve and merge the feature PR |

Everything else is agent-to-agent.

## Builder Agent Routing

The Orchestrator selects the correct Builder Agent for each task using `.team/builder_registry.yml`.

```
Task Contract (affected_verticals: api-layer)
    ↓
Orchestrator reads builder_registry.yml
    ↓
Finds: api-layer → model: codex-latest, language: python, framework: fastapi
    ↓
Invokes Builder Agent with that configuration
```

If a vertical has no registry entry → task is blocked, Architect notified. No routing to a default.

---

## Usage

1. Copy this template into your project or org-level repo
2. Fill in `.team/builder_registry.yml` with your project's verticals and models — **do this first**
3. Fill in `.team/verticals.yml` with engineer ownership
4. Fill in `CLAUDE.md` with project-specific context
5. All `agents/` and `docs/` files are reusable as-is
6. Pin agent model versions in `builder_registry.yml` and `agent-config.yml` before going live
