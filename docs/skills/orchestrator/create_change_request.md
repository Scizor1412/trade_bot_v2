# Skill: `create_change_request` v1

**Agent:** Orchestrator
**Interface contract:** See `AGENT_SKILLS.md`

---

## When This Skill Is Invoked

The user has commented on a PR requesting changes (while the issue is in `status:approved`). The Orchestrator detects a change request comment (GitHub PR review "Request changes" event, or a comment containing actionable feedback). This skill creates a sub-task contract from that feedback and routes it into the workflow.

---

## Execution Steps

### Step 1: Parse the user comment

Read the user's PR review comment or feedback comment. Extract:

- **What to change:** the specific behavioral or code change requested
- **Where:** file paths, functions, or components mentioned (if any)
- **Why:** the stated reason for the change (if given)

If the comment is too ambiguous to extract a specific change (e.g., "I don't like this" with no specifics), post a reply: "Could you specify what change you'd like? What should be different, and where?" — then stop. Do not create a contract until the request is actionable.

### Step 2: Determine scope

Classify the change:

| Change type | Action |
|---|---|
| Within the original issue's scope and vertical | Create sub-task. Link to parent issue. |
| Out of the original scope (new behavior, different vertical) | Create sub-task with `needs-design` flag if architectural. Post note: "This appears to be new scope. I've created a separate issue." |
| A bug introduced by the PR (regression) | Create sub-task with `bug` label. Mark as blocking if it affects acceptance criteria. |

### Step 3: Build the sub-task contract

Create a minimal Task Contract using the template at `contracts/ISSUE_CONTRACT.md`:

- **Summary:** imperative mood, one sentence describing the specific change
- **Context:** "Change requested by user on PR #{pr_id} for issue #{parent_issue_id}. Original issue: {parent_summary}. User feedback: {quoted_feedback}"
- **Scope In:** the specific change extracted in Step 1
- **Scope Out:** "Anything beyond the change requested in the user feedback"
- **Constraints:** inherit all constraints from the parent issue contract
- **Expected Outputs:** derive from the scope — what file or artifact changes
- **Acceptance Criteria:** write 1–2 GIVEN/WHEN/THEN criteria that directly test the requested change
- **Size:** XS or S only — if the requested change is M or larger, surface to user: "This change appears to be scope expansion beyond the original contract. Recommend a new issue rather than a PR change request."
- **Dependencies:** `#{parent_issue_id}`
- **Affected Verticals:** inherit from parent issue
- **Testing Strategy:** "Unit tests for the changed behavior"
- **Rollback Plan:** "Revert this sub-task PR — does not affect parent issue rollback"

### Step 4: Submit

1. Create a GitHub Issue with the sub-task contract
2. Apply labels: `status:intake`, `size:{XS/S}`, `vertical:{name}`, `change-request`, `parent:#{parent_issue_id}`
3. Post a comment on the original PR: "Change request received. Created sub-task #{new_issue_id}. This will be routed through the workflow and the fix will be submitted as a follow-up PR linked to this one."
4. Set the original PR issue to `status:blocked` (waiting for sub-task to complete)

### Step 5: Produce output

Return the structured JSON from `AGENT_SKILLS.md` (`create_change_request v1` output format).

---

## Hard Stops

Stop and ask the user if:
- The feedback is ambiguous and cannot be turned into a specific actionable change
- The requested change contradicts an accepted ADR — surface the conflict: "This change would contradict ADR-NNN. Should I create an ADR revision instead?"
- The PR already has 3 open sub-task change requests — escalate: "This PR has accumulated 3 change requests. Recommend closing this PR and opening a new one from a revised contract."
