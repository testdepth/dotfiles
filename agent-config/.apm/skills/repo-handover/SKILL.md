---
name: repo-handover
description: Prepare a cross-repository implementation handover when the current host repository owns fp tracking, OpenSpec, product context, or domain rules but the code change belongs in another repository. Use when work must move to a different repo without losing the host repo's issue and specification authority.
allowed-tools: Read Glob Grep Shell
argument-hint: "<fp-issue-id> <implementation-repo-path> [openspec-change]"
---

# Repository handover

Prepare a standalone brief for a new agent session rooted in the implementation repository. Keep product truth in the host repository by pointing the receiver to live sources rather than copying those sources into the implementation repository.

This skill is read-only. It prepares the handover but does not claim or update the issue, edit either repository, create a checkout, commit, push, deploy, or open a pull request.

## Inputs

Resolve these before continuing:

- **Host repository:** the git root of the current working directory.
- **Issue:** the fp issue ID supplied by the user. Resolve an abbreviation only when it has one unambiguous match.
- **Implementation repository:** the supplied local path, resolved to its git root.
- **OpenSpec change:** use the supplied change when present. Otherwise, derive it only from an explicit issue reference or one unambiguous match in the host repository.

Ask one focused question when an input is missing or ambiguous. Never infer the implementation checkout from a repository name when more than one local checkout could match.

## 1. Build the evidence table

Record the handover time. For each repository, record its absolute git root, primary remote URL, current branch, HEAD SHA, default branch, and initial `git status --short --branch`.

In the host repository:

1. Run `fp guide implement` and `fp context <issue-id>` from the host root.
2. Inspect the issue's parent, dependencies, sibling scope, and comments when they affect delivery or branch order.
3. Read the instruction and context files that exist, including `AGENTS.md`, `FP_AGENTS.md`, `CONTEXT.md`, and `README.md`.
4. If `openspec/` exists, read `openspec/config.yaml` and inspect the applicable change's lifecycle state, proposal, design, specs, and tasks.
5. If no OpenSpec change is linked, search by issue title and domain terms. Treat matches as candidates. Ask the user when more than one candidate could govern the work.

In the implementation repository:

1. Read its root `AGENTS.md`, `.goosehints`, `README.md`, and contributor guidance when present.
2. Read relevant nested instructions after locating the likely implementation area.
3. Inspect remotes, branches, open work visible in local refs, and candidate base commits. Establish whether a dependency is merged or requires an authorized stacked base.
4. Find the code, tests, schemas, and adjacent examples named by the issue or OpenSpec.

Build one evidence table:

| Concern | Source | Verified path, command, or ref | Finding |
|---|---|---|---|
| Issue scope and state | Host `fp` | ... | ... |
| Product behavior | Host OpenSpec | ... | ... |
| Vocabulary and hard guardrails | Host context, ADRs, instructions | ... | ... |
| Implementation and validation mechanics | Implementation instructions and code | ... | ... |
| Checkout base and dependencies | Git refs and issue dependencies | ... | ... |
| Delivery convention | Governing repository instructions | ... | ... |

Apply this authority split:

| Concern | Authority |
|---|---|
| Delivery scope, dependencies, and tracking state | Host issue |
| Required product behavior and acceptance scenarios | Host OpenSpec and accepted decisions |
| Domain terms and product guardrails | Host context, ADRs, and instructions |
| Code structure, style, and commands | Implementation repository instructions and code |
| How to run a check | Implementation repository |
| What behavior a check must prove | Host issue and OpenSpec |

Current code describes mechanics. It does not override an accepted product requirement. Treat two sources as conflicting only when following one would violate the other. On conflict, quote both passages and stop for a decision.

## 2. Extract the implementation contract

From the evidence table, extract:

- issue goal, deliverables, exclusions, dependencies, and explicit done conditions;
- applicable OpenSpec requirements, scenarios, tasks, lifecycle state, and approval readiness;
- domain distinctions and hard guardrails;
- affected implementation areas and adjacent examples;
- target-repository rules for tests, cost, data access, generated files, and documentation;
- external ticket key, branch convention, commit and pull-request title rules, PR base, review requirements, and permission to push or deploy;
- unresolved decisions.

Every scope statement must cite a file path, issue field, command, or git ref. Mark inferences. Do not absorb a sibling issue merely because its work is nearby.

Turn completion into a checkable gate list. Cover every issue deliverable, applicable OpenSpec scenario, target-repository validation, documentation obligation, dependency state, and delivery requirement. Passing tests alone is not completion unless the live sources say so.

## 3. Recommend the checkout

Recommend a new session rooted in a clean implementation checkout.

- Prefer a new worktree when the inspected checkout is dirty, owns another branch, or contains unrelated files.
- Name the exact remote, base ref, base SHA, dependency merge state, and rationale.
- Use an unmerged dependency as the base only when the host issue or user authorizes stacked delivery.
- Show setup commands without running them.
- Block the handover when no authorized base can be established.

Use the repository remote URL as its identity. Absolute paths are local convenience pointers. Tell the receiver to verify both before work starts.

## 4. Write the receiver prompt

Return a copy-ready prompt under `## Receiver prompt`. It must stand alone when pasted into a new session rooted in the implementation checkout.

Use this structure:

```markdown
# Implement <issue-id>: <title>

## Handover snapshot
<time, repository remote identities, local roots, branches, HEAD SHAs, and expected base SHA>

## Repository roles and authority
<project-specific authority table and conflict rule>

## Refresh live context before work
<exact file reads and commands; every fp command uses `cd <host-root> && fp ...`>

Stop and re-plan if the issue scope, dependency state, OpenSpec lifecycle, repository identity, or expected base SHA changed after the snapshot.

## Scope and completion gates
<traceable deliverables, exclusions, dependencies, scenarios, and individually checkable done conditions>

## Hard guardrails
<constraints with source paths>

## Implementation starting points
<target files, symbols, examples, exact base ref, and base SHA>

## Work sequence
1. Verify both repository identities, the clean implementation checkout, and the expected base SHA.
2. Read the implementation instructions and refresh the host issue and applicable OpenSpec.
3. Claim and comment on the issue using host-rooted fp commands.
4. Present a short plan before editing.
5. Change implementation-repository files only. Host writes are limited to fp tracking and workflow-generated tracking artifacts unless the scope names another host artifact.
6. Run the validation contract from its named working directories.
7. Add host-rooted fp comments at each milestone and when blocked.
8. Review the final diff against the starting SHA and remove unrelated changes.
9. Add a final fp comment with files changed, checks and results, commit or PR details, dependencies, and omitted validation with reasons.
10. Mark the issue done only after every completion gate passes. Follow host instructions for generated tracking files such as a development log.

## Validation contract
<commands, working directories, environment needs, expected results, behavioral evidence, and checks that cannot run>

## Safety boundary
<approval requirements for deployment, apply, migration, production/shared-environment mutation, paid cloud queries, or production data access>

## Tracking and delivery
<host-rooted fp commands, allowed host mutations, external ticket key, branch/commit/PR rules, reviewers, and push/deploy authority>

## Open questions
<only unresolved decisions; write "None" when empty>
```

The prompt must state:

- Run every fp command from the host repository.
- Read OpenSpec and domain context from the host repository.
- Change code and run implementation checks in the implementation repository.
- Host writes normally consist of fp metadata and tracking files generated by the host workflow. Edit product specs, glossary, ADRs, or source files only when the scoped work requires them.
- Keep unrelated changes in both checkouts untouched.
- Get user approval before deployment, infrastructure apply, migration, production or shared-environment mutation, paid cloud execution, or production data access unless the live issue explicitly authorizes it.

If no repository instruction provides a safe validation command, list the intended check and ask before running anything costly or stateful.

## 5. Verify

Before returning an executable prompt, confirm:

- both local roots resolve to repositories with the recorded remotes;
- every referenced file and OpenSpec path exists;
- `fp context <issue-id>` succeeds from the host root;
- OpenSpec lifecycle permits implementation under the host workflow;
- scope matches the issue and excludes sibling tickets;
- the proposed base ref and SHA follow verified dependencies;
- each guardrail and completion gate has evidence;
- validation commands come from the implementation repository and include working directories;
- missing ticket keys, review rules, or permissions are marked as blockers rather than guessed;
- the receiver can execute the prompt without this conversation.

Unresolved repository identity, issue identity, authority conflict, unavailable required source, OpenSpec approval, base ambiguity, or unsafe validation blocks an executable prompt. Return the evidence gathered and the smallest questions needed to unblock it.

## Output

Return:

1. `## Checkout recommendation`, with repository identity, target root, exact base ref and SHA, and setup commands or blocker.
2. `## Receiver prompt`, with the standalone brief, or `Blocked` when verification fails.
3. `## Handover verification`, with the completed evidence table and unresolved blockers.

Save the brief only when the user asks. Keep a saved brief in the host repository or another user-selected location so the implementation repository does not become a second source of product truth.
