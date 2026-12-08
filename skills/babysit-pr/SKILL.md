---
name: babysit-pr
description: Use when the user runs /babysit-pr or asks to "babysit this PR/MR", "watch CI and fix it until it's green, then merge", "get this MR merged", or wants /autofix-pr behaviour on a GitLab merge request. It finds the open PR (GitHub) or MR (GitLab) for the current branch, waits for its pipeline, fixes failures and pushes with /cap until it passes, rebases on conflicts, and merges when it's green. Not for watching only (use monitoring-gitlab-pipeline), and not for opening a PR (use /capr).
allowed-tools: [Bash, Read, Edit, Write, Grep, Glob, Skill, ToolSearch, PushNotification]
---

# babysit-pr

A local, forge-agnostic `/autofix-pr`. Keep the current branch's PR/MR moving until it merges: wait for CI, fix what breaks, push, and merge once it's green. The user typed `/babysit-pr`, which means they've already decided they want this merged, so don't ask for confirmation along the way. Stop only for the cases in **Stop conditions**.

`$SKILL_DIR` below is this skill's base directory.

## 1. Find the PR/MR

- `git branch --show-current`. Empty or the default branch → say so and stop.
- `git status --porcelain`. Uncommitted changes → stop: "You have uncommitted changes that aren't on the PR yet. Commit them (/cap) or stash them, then rerun." Fix commits made later would otherwise pull them in.
- `git remote get-url origin` → the forge. `github.com` means GitHub, anything else means GitLab. For GitLab, take `HOST` and `PROJECT` (`group/sub/project`, no `.git`, URL-encoded as `group%2Fsub%2Fproject`) from both the `git@host:path.git` and the `https://host/path.git` forms.
- **GitHub:** `gh pr view --json number,url,state,isDraft,baseRefName,headRefOid`
- **GitLab:** load the token without printing it (`TOKEN=$(jq -r '.env.GITLAB_PERSONAL_ACCESS_TOKEN' "$CLAUDE_CONFIG_DIR/settings.json")`), then
  `curl -sS --header "PRIVATE-TOKEN: $TOKEN" "https://$HOST/api/v4/projects/$PROJECT/merge_requests?source_branch=$BRANCH&state=opened"` → take `.[0]`: `iid`, `web_url`, `target_branch`, `sha`.
- No open PR/MR → say `No open PR/MR for <branch>.` and stop. Don't open one; that's /capr's job.
- `git fetch origin` and make sure the local HEAD equals the PR/MR head sha. If the local branch is ahead, push it first (`git push`). If it's behind or has diverged, stop and report it.

Report one line: `Babysitting <PR #n | MR !n>: <url>`.

## 2. Propose the goal

Run `ToolSearch` with the query `goal`. If a tool that proposes or sets a session goal comes back, propose this condition:

> `<PR/MR url>` is merged, or /babysit-pr has stopped and reported why (it gave up after 3 fix attempts, or the PR/MR is blocked on something only the user can do).

If no such tool is available, carry on without one. The background poller in step 3 keeps the loop going on its own.

## 3. Wait for the pipeline

Run the poller with `run_in_background: true`, from the repo root:

```bash
bash "$SKILL_DIR/scripts/wait-pipeline.sh" github <pr-number> <head-sha>
bash "$SKILL_DIR/scripts/wait-pipeline.sh" gitlab <HOST> <PROJECT-url-encoded> <mr-iid> <head-sha>
```

Always pass the sha you expect CI to run on (the one you just pushed), so a stale pipeline from an earlier commit never counts. Then end your turn with one line: `Waiting for the pipeline on <sha:8>…`. The harness wakes you when the poller exits. Don't poll by hand while it runs.

When it exits, read its `RESULT=` line:

| RESULT | Next |
|---|---|
| `success`, `skipped`, `none` | step 5 (merge) |
| `failed`, `canceled` | step 4 (fix) |
| `manual` | GitLab is waiting on a manual job → **Stop: blocked** |
| `merged` / `closed` | someone else finished it → report, notify, done |
| `timeout` / `error` / missing line | **Stop: gave up**, quoting the output |

## 4. Fix a failed pipeline

Keep a counter of fix-and-push cycles, starting at 0. If it's already 3, **Stop: gave up**.

1. **Read the failure, not just its name.**
   - GitHub: `gh pr checks <n>` for the failed checks, then `gh run view <run-id> --log-failed`.
   - GitLab: list the failed jobs with `GET /projects/$PROJECT/pipelines/<pipeline-id>/jobs?scope[]=failed`, then fetch each one's log with `GET /projects/$PROJECT/jobs/<job-id>/trace` (or `mcp__gitlab__download_job_log`). The pipeline id is the MR's `head_pipeline.id`.
   - `canceled` with no failed job usually means someone canceled the pipeline, or a newer push replaced it. Re-read the PR/MR. If the head moved, go back to step 3 with the new sha. If it didn't, **Stop: blocked**.
2. **Find the root cause** (superpowers:systematic-debugging). Fix the code, test, lint or config so it's actually correct. Never skip, delete, `xfail` or loosen a test, mark a job `allow_failure`, or edit the CI config just to turn it green. If the right fix means changing what a test expects, or the failure is outside the repo (a secret, a runner, an outage), **Stop: blocked**.
3. **Check it locally** when you can: run the failing job's command (lint, type-check, the failing test file). Don't push a fix you saw fail locally.
4. **Push** by invoking the `cap` skill. Increment the counter, take the new HEAD sha, and go back to step 3.

## 5. Merge

Re-read the PR/MR state first:

- **GitHub:** `gh pr view <n> --json state,isDraft,mergeable,mergeStateStatus,reviewDecision`
- **GitLab:** `GET /projects/$PROJECT/merge_requests/<iid>` → `state`, `draft`, `detailed_merge_status`, `has_conflicts`, `sha`

Then:

- **Conflicts or behind the target branch.** GitHub: `mergeStateStatus` is `DIRTY` or `BEHIND`, or `mergeable` is `CONFLICTING`. GitLab: `has_conflicts`, or `detailed_merge_status` is `conflict` or `need_rebase`. In those cases:
  `git fetch origin && git rebase origin/<target>`, resolve any conflicts (mattpocock-skills:resolving-merge-conflicts), run the checks that cover the conflicting files, then `git push --force-with-lease`. This is the **only** force-push allowed, and it's always `--force-with-lease`. A rebase doesn't count as a fix attempt. Back to step 3 with the new sha. If a conflict needs a decision about intent (both sides changed the same logic in different ways), `git rebase --abort` and **Stop: blocked**.
- **Blocked on a person**: draft, approvals missing (`reviewDecision` `REVIEW_REQUIRED`/`CHANGES_REQUESTED`, or `not_approved`), unresolved threads (`discussions_not_resolved`), or any other `BLOCKED`/`blocked_status` → **Stop: blocked**. Never mark it ready, approve it, or resolve threads yourself.
- **Mergeable**: merge it.
  - GitHub: `gh pr merge <n> --merge --delete-branch`
  - GitLab: `curl -sS -X PUT --header "PRIVATE-TOKEN: $TOKEN" "https://$HOST/api/v4/projects/$PROJECT/merge_requests/<iid>/merge?should_remove_source_branch=true&sha=<head-sha>"`. Passing `sha` makes GitLab refuse the merge if the head moved after you last checked it.
  - If the merge call fails, re-read the state once and act on it. A second failure → **Stop: blocked** with the API's message.

On success: send `PushNotification`, title `Merged: <branch>`, body `<PR #n | MR !n> <url>`. Report in one line. If the session is inside a task worktree, offer `/finish-task`. Don't run it unasked.

## Stop conditions

Each one ends the babysitting. Send a `PushNotification` (load it with ToolSearch if needed), then report what happened, the PR/MR URL, and what the user should do next. If a session goal is active and a tool to pause it exists, pause it with the same reason.

- **Gave up:** 3 fix cycles without a green pipeline, a poller timeout or error. Title `Babysit gave up: <branch>`. List each attempt in one line (what failed, what you changed).
- **Blocked:** draft, approvals, unresolved threads, a manual job, a canceled pipeline, an external failure, a conflict that needs a decision, a test whose expectation should change. Title `PR/MR blocked: <branch>`, naming the blocker.
- **Merged or closed by someone else:** title `PR/MR <merged|closed>: <branch>`.

## Never

- Merge with failing or still-running CI, or with `--admin` or any other override.
- Push with `--no-verify`, or force-push without `--force-with-lease`.
- Weaken tests or CI to get to green (see step 4).
- Print the GitLab token.
