---
name: finish-task
description: Wraps up a task begun with start-task. Run from inside its worktree, it checks that the work has landed on the default branch (merged, cherry-picked, or MR/PR merged including squash), warns and asks if anything would be lost, stops docker services started from the worktree, removes the worktree, deletes the local and origin branches, and fast-forwards main. Use when the user runs /finish-task or says "finish this task", "the MR is merged, clean up", "done with this branch, remove the worktree" or "tidy up this worktree". Not for pausing a task or bulk cleanup of many merged branches (use /clean_gone).
allowed-tools: [Bash, ExitWorktree, ToolSearch, AskUserQuestion]
---

# Finish task

This is the counterpart of `start-task`. Deleting a worktree and its branches can't be undone, so first check that nothing would be lost. Then clean up completely, leaving no stale branches, containers or worktree folders behind.

## 1. Check what would be lost

From inside the worktree, run the script from the skill's base directory:

```bash
<skill-base-dir>/scripts/check-task.sh
```

It fetches origin and prints `key=value` lines without changing anything. If it reports `error=…`, say so and stop. Either the session is in the main checkout, which this skill never removes, or HEAD is detached.

**Has the work landed on the default branch?** Any one of these is enough:
- `merged=yes`: merged normally
- `unapplied_commits=0`: every commit's patch is already on the default branch, for example cherry-picked
- `commits_ahead=0`: the branch never had commits of its own
- **its MR/PR was merged and covered `head_sha`.** A squash merge creates a new commit, so neither git check can see it. Ask the forge only if the checks above didn't settle it:
  - **GitLab:** `curl -sS --header "PRIVATE-TOKEN: $TOKEN" "https://<host>/api/v4/projects/<url-encoded-path>/merge_requests?source_branch=<branch>&state=merged"`, with `TOKEN=$(jq -r '.env.GITLAB_PERSONAL_ACCESS_TOKEN' "$CLAUDE_CONFIG_DIR/settings.json")`. Never print the token. Compare each MR's `sha` with `head_sha`.
  - **GitHub:** `gh pr list --head <branch> --state merged --json number,url,headRefOid`, and compare `headRefOid` with `head_sha`.

  If the merged MR/PR's head is older than `head_sha`, someone committed after the merge. Those later commits haven't landed, so treat them as unlanded.

**What blocks a silent delete:**
- the work hasn't landed
- `uncommitted_files > 0`: those edits exist only in this folder
- work that hasn't landed and also has `unpushed_commits > 0`: those commits exist only on this machine

If anything blocks, show exactly what would be lost: `git status --short` for the files, and `git log --oneline origin/<default>..HEAD` for the commits. Then ask with AskUserQuestion: "Delete anyway" or "Cancel". On cancel, change nothing and stop. If nothing blocks, go ahead without asking. The user already said `/finish-task`, and merged work needs no second confirmation.

## 2. Stop services started from the worktree

Containers left running from a deleted folder are hard to trace and keep their ports busy.

- **Docker:** run `docker compose ls --all --format json`. For each project whose `ConfigFiles` sit under the worktree path, run `docker compose -p <name> down`. If the Docker socket is unreachable, nothing is running, so move on.
- **Other processes:** `lsof -d cwd 2>/dev/null | grep "<worktree>"` shows what's running in the folder. Leave interactive shells alone, since they're usually the user's own terminal panes, and that includes this session's shell. If you see dev servers (node, bun, java, python…), list them and ask before stopping them, because you can't tell who started them.

## 3. Leave and remove the worktree

1. **Get the session out first.** Removing the folder you're standing in breaks every later command. Call `ExitWorktree` with `action: "keep"`, loading it with ToolSearch if needed. If it says no worktree session is active (the worktree came from an earlier session), `cd` to `main_checkout` instead.
2. **From `main_checkout`:**
   ```bash
   git worktree remove <worktree>   # --force only if the user accepted losing uncommitted files
   git worktree prune
   git branch -d <branch>           # -D when squash-merged or the user said delete anyway
   ```
   `-d` only deletes what git itself sees as merged. After a squash merge or an accepted warning, its refusal is expected, so use `-D`.
3. **Origin branch:** if `remote_branch=yes`, run `git push origin --delete <branch>`. If the MR already deleted it, skip this step.

## 4. Update main

- If the main checkout is on the default branch with a clean tree, run `git pull --ff-only`.
- Otherwise run `git fetch origin <default>:<default>`, which fast-forwards the local default branch without checking it out.

If either refuses, local main has commits of its own. Report that and leave it alone. Never force-update it.

## 5. Report

Keep it to a few lines:
- the worktree removed
- branches deleted (local, and origin or "already gone")
- services stopped
- main now at `<short sha>`, or why it wasn't updated
- anything the user accepted losing, so there's a record of it
