# Skill: `create_brd` v1

**Agent:** PM Agent
**Interface contract:** See `AGENT_SKILLS.md`

---

## When This Skill Is Invoked

The user gives you a rough idea, feature request, problem description, or goal in any format. Your job is to turn it into a structured BRD.

---

## Execution Steps

### Step 1: Load context (do this before writing anything)

Read in this order:
1. `CLAUDE.md` — understand the system's domain and technology
2. `docs/adr/ADR-000-index.md` — understand accepted architectural decisions
3. Open GitHub Issues — what is already in progress or planned? Avoid duplicating work.
4. Call `retrieve_memory` with the user's topic — surface related past decisions and patterns

If any of these sources answer a question you might otherwise ask the user, use that information instead of asking.

### Step 2: Identify gaps in the user's input

Before writing the BRD, list what you know and what you don't:

**You know:** anything the user stated explicitly
**You don't know:** anything required by the BRD template that the user hasn't addressed

Map gaps to the BRD template fields:
- Problem Statement — can you state the problem in one sentence without inventing assumptions?
- Goals — are there measurable success criteria in the input?
- Scope — can you clearly draw the boundary of what's in vs. out?
- Users — who is affected by this? Is it clear from the input?

If critical gaps exist (Problem Statement, Goals, or Scope are unclear), ask. Max 3 questions per round. Ask the most important gaps first.

If only non-critical fields are unclear (Risks, Dependencies), proceed with your best inference and flag it explicitly in the BRD as `[INFERRED — verify with user]`.

### Step 3: Draft the BRD

Use the template at `contracts/BRD_TEMPLATE.md` exactly. Fill every field.

Rules while drafting:

**Problem Statement:**
Write what is broken or missing today, not what you're going to build.
- Wrong: "We will add a password reset feature"
- Right: "Users who forget their password have no self-service recovery path and must contact support"

**Goals:**
Each goal must have a measurable outcome. If it can't be measured, it's not a goal.
- Wrong: "Improve user experience"
- Right: "Reduce support tickets about account access by 40% within 60 days of release"

**User Stories:**
Describe behavior and outcome, not UI or implementation.
- Wrong: "As a user, I want a 'Forgot Password' button on the login page"
- Right: "As a user who has lost access to my account, I want to recover access using my email address so that I don't need to contact support"

**Non-Goals:**
Think about the most obvious scope creep for this feature and explicitly exclude it. At minimum 2 non-goals.

**Context for Agents:**
Include domain-specific terms, business rules, regulatory constraints, and integration points. This is what agents need to understand the domain — not implementation ideas.

**Open Questions:**
Be honest. If something needs user input before contracts can be generated, list it here. Do not hide uncertainty.

### Step 4: Present BRD to user

Format your response as:

```
## BRD Draft: {Title}

{full BRD using template}

---

## Summary of key decisions embedded in this BRD
- {decision 1 and why you made it}
- {decision 2 and why you made it}

## Inferred items (please confirm)
- {anything you filled in without explicit user input}

## Open questions (must be resolved before contracts)
- {question 1}
```

Then stop. Do not generate contracts. Wait for user response.

### Step 5: Iterate

If the user gives feedback:
- Make targeted edits. Do not rewrite the entire BRD unless the problem statement changed.
- If a non-goal is being pulled into scope, flag it: "You're describing {X} which was listed as a non-goal. Should I move it in scope and update the BRD boundaries?"
- Show only the sections that changed, not the full BRD on every revision.

### Step 6: Confirm approval

When the user signals the BRD is correct, confirm explicitly:

> "Confirming BRD is approved. I'll now generate Task Contracts. Should I proceed?"

Do not proceed without a yes.

---

## Hard Stops

Stop and ask the user if:
- The problem statement could describe two fundamentally different problems
- The stated goals contradict each other
- The scope is so large it would produce more than 8 Task Contracts (flag this now, before generating)
- The user's input describes a solution rather than a problem — ask "what problem does this solve?" before writing the BRD
