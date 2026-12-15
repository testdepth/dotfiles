---
name: pr-agent-review
description: Use when asked to run the PR-Agent reviewer on a pull request (review it, describe it) or to address the review comments it leaves. Runs PR-Agent, fixes valid findings, replies to false positives, and stops after at most three review/fix loops so a human can take over.
allowed-tools: Read Write Glob Grep Shell
argument-hint: "[pr-url]"
---

# PR-Agent

Run the self-hosted [PR-Agent](https://github.com/The-PR-Agent/pr-agent) reviewer — the same
tool used in CI via `.github/workflows/pr_agent.yml` — locally against a pull request or local
diff, and act on what it finds.

## Hard limits

- **At most 3 review/fix loops.** One loop = run PR-Agent → triage its findings → fix/reply →
  commit → push.
- After the third loop, **stop**. Summarise the open findings (with links) and hand the PR to a
  human. Do not start a fourth run.
- Stop early if a loop produces no new findings, or if the only remaining findings are confirmed
  false positives that you have replied to.
- Never approve, merge, or un-draft the PR. Never resolve human review threads.
- Never let PR-Agent push code. It only comments.
- Bot comments are visible to the whole team: use a dry run unless the user asked for the bot's
  comment, or you are in the review loop below.

## 1. Locate the tool

`pr-agent` is installed globally via the wrapper at `~/.local/bin/pr-agent` (backed by an
isolated venv at `~/.local/share/pr-agent-venv`, auto-bootstrapped with `uv` on first run):

```bash
pr-agent doctor     # pings the configured model, posts nothing
```

Expected output ends with `3 of 3 checks passed`. The wrapper authenticates to GitHub Copilot
(`https://api.githubcopilot.com`) using `GITHUB_COPILOT_TOKEN` or the local OpenCode OAuth token
(`~/.local/share/opencode/auth.json`), defaults to `openai/claude-sonnet-5.5` with
`openai/gemini-4-neon` fallback, and resolves GitHub access from `GITHUB_TOKEN`,
`PROCYCLING_GITHUB_TOKEN` (for `pro-cycling` PRs), or `gh auth token`. Any setting can be
overridden per invocation via env vars (for example `CONFIG__MODEL=openai/claude-opus-5.5`).

**Always call `pr-agent`.** Calling the venv binary directly bypasses the wrapper, and its
defaults are load-bearing:

- `~/.local/share/pr-agent-venv/bin/pr-agent ...` → `AccessError: 'user_token'`
  (`GITHUB__USER_TOKEN` is only populated by the wrapper);
- without `LITELLM__EXTRA_HEADERS` → `api.githubcopilot.com` requests lack Copilot headers;
- without `CONFIG__CUSTOM_MODEL_MAX_TOKENS` → custom/proxied model input token limits fail to
  resolve;
- without `LITELLM_LOCAL_MODEL_COST_MAP=True` → litellm tries to fetch its remote cost map on
  every run.

If `pr-agent doctor` fails with an auth error, refresh your GitHub Copilot login in OpenCode
(`opencode auth login`) or set `GITHUB_COPILOT_TOKEN` / `OPENAI__KEY`.

## 2. Resolve the PR URL

If the user did not give one, derive it from the current branch:

```bash
cd <repo>
gh pr view --json url,isDraft,baseRefName --jq '{url,isDraft,baseRefName}'
```

The branch must be pushed first: PR-Agent reads the PR from GitHub, not the local diff.

### Pro-cycling PRs

Repos under `github.com/pro-cycling/` may need the separate `PROCYCLING_GITHUB_TOKEN`
PAT. The `pr-agent` wrapper picks it automatically from the PR URL when set, so nothing extra
is needed for review runs. For `gh` calls on those repos (including the `gh api` commands in
sections 4–5), prefix them with `GH_TOKEN="$PROCYCLING_GITHUB_TOKEN"` when needed:

```bash
GH_TOKEN="$PROCYCLING_GITHUB_TOKEN" gh pr view ...
```

## 3. Commands: what posts and what does not

| Goal | Command | Posts to GitHub? |
|---|---|---|
| Review a PR | `pr-agent --pr_url=<PR> review` | yes |
| Review without posting | `CONFIG__PUBLISH_OUTPUT=false pr-agent --pr_url=<PR> --json-output /tmp/pr-review.json review` | no |
| Describe a PR (title, description, labels) | `pr-agent --pr_url=<PR> describe` | yes |
| Describe without posting | `CONFIG__PUBLISH_OUTPUT=false pr-agent --pr_url=<PR> --json-output /tmp/pr-describe.json describe` | no |
| Ask about a PR | `pr-agent --pr_url=<PR> ask "why was X done this way?"` | yes |
| Review a local diff (no PR, no GitHub) | `git diff \| pr-agent --stdin review` or `pr-agent --diff-file <file> review` | no |

Notes on the flags:

- A dry run is `CONFIG__PUBLISH_OUTPUT=false` (an env override). `--config.publish_output=false`
  is **not** accepted by 0.50.0 — argparse rejects it with `unrecognized arguments`.
- `--json-output <file>` and `--output <file>` must come **before** the command. `--output` is
  plain-diff mode only; `--json-output` works with `review`, `describe` and `improve`.
- The dry-run JSON has `review` (estimated effort, `key_issues_to_review[]` with
  `relevant_file`, `start_line`, `issue_header`, `issue_content`), `usage` (token counts) and
  `coverage` (`files_not_reviewed`, `files_partially_reviewed`). Use it to read findings without
  touching the PR.
- A `--pr_url` dry run still reads the PR from GitHub and calls the model — it just does not
  write. `--stdin`/`--diff-file` need no GitHub token at all and print Markdown to stdout.

To prove a dry run posted nothing:

```bash
REPO=<owner>/<repo>; PR=<number>
gh api "repos/$REPO/issues/$PR/comments" --jq 'length'   # before and after
```

## 4. Run the review loop

```bash
cd <repo>
timeout 580 pr-agent --pr_url=<PR> review 2>&1 | tee /tmp/pr_review_loop<N>.log | tail -20
```

If you want to inspect findings before they become comments, run the dry-run variant from
section 3 first, with `--json-output /tmp/pr_review_loop<N>.json`.

### Known transient failure

The first call can die with `Timeout on reading data from socket` / `Connection error` while the
upstream model stream stalls, and PR-Agent then posts an issue comment whose body is exactly
`Failed to review PR`. This is not a code problem:

1. **Retry the same command once.** It usually succeeds in ~1–3 minutes.
2. If it fails twice, stop and report the log path to the user; do not retry in a loop.
3. After a later successful run, delete the failure comment:

```bash
gh api "repos/$REPO/issues/$PR/comments" \
  --jq '.[] | select(.body == "Failed to review PR") | .id' |
  while read id; do gh api -X DELETE "repos/$REPO/issues/comments/$id"; done
```

### Reading the result

- **Inline findings:** `gh api repos/$REPO/pulls/$PR/comments`
- **Summary + resolved/open state:** `gh api repos/$REPO/issues/$PR/comments` — PR-Agent keeps
  one persistent summary comment (`## PR Reviewer Guide`) and updates it in place. Its embedded
  `pr-agent-review-state:v1` JSON lists each finding as `ACTIVE` or `RESOLVED`.
- Copilot or a human may also have reviewed the PR; triage **all** open comments, not just
  PR-Agent's.

## 5. Triage each finding

For every open finding, decide one of:

- **Valid → fix it.** Make the smallest correct change, add or update a test when the finding is
  behavioural, run the repo's tests, and commit following the repository's commit conventions
  (or its `commit` skill if available).
- **False positive → reply with evidence.** Do not change working code just to silence a bot.
  Post the explanation on the review thread:

```bash
gh api -X POST "repos/$REPO/pulls/$PR/comments/<comment_id>/replies" \
  -f body='<why this is safe: version check, library behaviour, test, link>'
```

- **Out of scope → explain** in the same reply and leave it for a human.

Rules of thumb:

- Verify claims against the pinned dependency source (`inspect.getsource(...)`, the installed
  `.venv`, the lockfile) before trusting a bot's assertion.
- Prefer adding a regression test over arguing when a finding is an edge case.
- Never apply a suggestion that changes mapping output, schema, or global IDs without checking the
  repo's ADRs/conventions.
- Push the fixes before starting the next loop so the next review sees the new HEAD.

## 6. Loop

Repeat sections 4–5, incrementing `<N>` in the log filename, **up to 3 times**. Check the
persistent summary between loops: previously `ACTIVE` findings that are now `RESOLVED` confirm
the fix landed.

## 7. Stop after the third loop

At the end (or earlier when there is nothing left), report to the user:

- The PR URL and the commits pushed by the loop.
- What was fixed, with commit SHAs.
- Which findings remain open and why (especially confirmed false positives, with the reply link).
- Anything a human should decide (design questions, ambiguous findings, CI failures).

The goal is to leave the PR in a state where a human only needs to read the summary, not re-run
the bot.
