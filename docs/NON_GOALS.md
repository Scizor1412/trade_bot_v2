# Section 9: Non-Goals

## Purpose

Non-goals prevent scope creep in the operating system itself. Every item listed here has been explicitly considered and deliberately excluded. If someone proposes adding one of these, the answer is no unless a new ADR argues otherwise.

---

## This System Does NOT:

### 1. Replace engineering judgment

Agents are tools. They do not make architectural decisions, approve their own work, or determine what is worth building. Every agent output is reviewed by a human before it has effect.

If an agent produces a 95% correct answer and an engineer approves it without reading it, the failure is the engineer's — not the system's.

---

### 2. Manage project timelines, sprints, or resource allocation

This system defines how work is done, not when or by whom at a resource level. Sprint planning, capacity management, and scheduling are the PM's domain, managed in whatever tool the team uses (Jira, Linear, GitHub Projects, etc.).

This system produces SLA targets per task size — it does not produce Gantt charts.

---

### 3. Automatically deploy to production

The deployment gate (Gate 4) is a go/no-go checkpoint. What happens after the gate is defined in the project-specific CI/CD pipeline, not here. This system does not trigger deployments, manage environments, or rollback infrastructure beyond what's defined in the project's deploy pipeline.

---

### 4. Self-modify its own workflow rules

The Orchestrator reads workflow rules from `workflow/ORCHESTRATOR_RULES.md`. It does not rewrite that file. Agents cannot modify their own skill definitions. The system's rules are files, not database records — they change through the same PR process as all other code.

---

### 5. Learn from external codebases or public sources

The memory system only stores validated outputs from this team's own work. It does not scrape GitHub, consume open-source patterns, or import external knowledge bases. All learning is internal and traceable to a specific issue.

---

### 6. Replace human onboarding or mentorship

This playbook describes how the system operates. It is not a substitute for teaching engineers how to think, debug, or grow. The structure here reduces friction and ambiguity — it does not produce senior engineers from junior ones.

---

### 7. Handle HR, compensation, or team hiring

Out of scope, obviously — but stated because "operating system" is broad enough that someone might ask.

---

### 8. Define infrastructure provisioning

This system assumes infrastructure exists. It does not define how Postgres, Redis, GitHub Actions, or agent runtimes are provisioned or managed. Those are defined per project in `docs/runbooks/` or separate infrastructure repositories.

---

### 9. Produce "intelligent" task prioritization

The PM prioritizes the backlog. The Orchestrator executes in priority order. The system does not auto-prioritize based on business value, user signals, or predictive models. Prioritization requires human judgment about business context that agents do not have.

---

### 10. Work without GitHub

GitHub is the source of truth for issues, PRs, and code. This system is designed around GitHub's primitives (labels, branch protection, CODEOWNERS, Actions). Adapting it to another platform is possible but outside scope — and requires a new ADR.

---

### 11. Support fully autonomous operation

There is always a human in the loop at every gate. The system can be highly automated but never fully autonomous. Human sign-off is required before deployment, before ADRs are accepted, and before merging code. This is a deliberate constraint, not a limitation to engineer around.

---

### 12. Prescribe technology choices

This system defines structure, conventions, and process. It does not mandate programming languages, frameworks, databases, or cloud providers. Those are project-level decisions captured in ADRs. The only technological constraint is the agent platform (Antigravity, Claude, Codex, Postgres/pgvector) — which is defined as a context assumption, not a requirement of the operating model itself.
