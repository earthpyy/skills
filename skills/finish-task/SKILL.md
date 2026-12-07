---
name: finish-task
description: Wraps up a task that start-task began. Checks that the current worktree's work has landed on the default branch (merged, cherry-picked, or MR/PR merged), warns and asks if anything would be lost, stops services started from the worktree, removes the worktree, deletes the local and origin branches, and fast-forwards main. Use when the user runs /finish-task or says "finish this task", "clean up this worktree", "done with this branch, remove it" or "the MR is merged, tidy up". Not for leaving a worktree temporarily, and not for bulk cleanup of many merged branches (use /clean_gone).
allowed-tools: [Bash, ExitWorktree, ToolSearch, AskUserQuestion]
---

# Finish task

This is the counterpart of `start-task`. Deleting a worktree and its branches can't be undone, so check first that nothing is lost, then clean up completely, leaving no stale branches, containers or worktrees behind.

## 1. Check what would be lost

Run from inside the worktree:

```bash
<this-skill-dir>/scripts/check-task.sh
```

The script fetches origin and prints `key=value` lines. If it reports `error=not inside a linked worktree`, the session is in the main checkout. Say so and stop, because this skill only removes worktrees.

Then decide whether the work has **landed** on the default branch. Any of these counts:
- `merged=yes`: the branch was merged normally
- `unapplied_commits=0`: every commit was cherry-picked, or the patches are already there
- `commits_ahead=0`: the branch never had its own commits
- **its MR/PR was merged.** A squash merge creates a new commit, so neither git check sees it. Ask the forge:
  - **GitLab:** `curl -sS --header "PRIVATE-TOKEN: $TOKEN" "https://<host>/api/v4/projects/<url-encoded-path>/merge_requests?source_branch=<branch>&state=merged"`, with `TOKEN=$(jq -r '.env.GITLAB_PERSONAL_ACCESS_TOKEN' "$CLAUDE_CONFIG_DIR/settings.json")`. Never print the token.
  - **GitHub:** `gh pr list --head <branch> --state merged --json number,url`

  Only check the MR/PR when the git checks didn't already settle it.

Things that block a silent delete:
- the work hasn't landed
- `uncommitted_files > 0`: those edits exist only in this worktree
- the work hasn't landed and `unpushed_commits > 0`: those commits exist only on this machine

If any of these applies, show exactly what would be lost (the uncommitted files from `git status --short`, and the unlanded commits from `git log --oneline origin/<default>..HEAD`). Then ask with AskUserQuestion: "Delete anyway?" or "Cancel". On cancel, change nothing. If nothing blocks, carry on without asking. The user typed `/finish-task`, and a merged branch needs no second confirmation.

## 2. Stop services started from the worktree

Containers or dev servers left running from a deleted folder are hard to track down later.

- **Docker:** `docker compose ls --all --format json` lists projects with their `ConfigFiles`. For each project whose config file is under the worktree path, run `docker compose -p <name> down`. If the Docker socket is unreachable, Docker isn't running, so there's nothing to stop.
- **Other processes:** `lsof -d cwd 2>/dev/null | grep "<worktree>"` shows processes running in the worktree. Interactive shells are usually the user's own terminal panes, so leave them. List any dev servers (node, bun, java, python…) and ask before stopping them, because you can't tell whether this session started them.

## 3. Leave and remove the worktree

1. Move the session out. Call `ExitWorktree` with `action: "keep"` (load it with ToolSearch if needed). If it reports that no worktree session is active, for example because the worktree came from an earlier session, `cd` to `main_checkout`. Removing the folder the session is standing in would break every later command.
2. From the main checkout, run:
   ```bash
   git worktree remove <worktree>     # add --force only if the user accepted losing uncommitted files
   git worktree prune
   git branch -d <branch>             # use -D if it was squash-merged or the user said delete anyway
   ```
   `-d` refuses to delete a branch that isn't merged by git's own check. After a squash merge or an accepted warning, that refusal is expected, so use `-D`.
3. If `remote_branch=yes`, run `git push origin --delete <branch>`. If the remote branch is already gone (for example, the MR deleted it), skip this step.

## 4. Update main

- If the main checkout is on the default branch with a clean tree, run `git pull --ff-only`.
- Otherwise, update the local default branch without checking it out: `git fetch origin <default>:<default>`. That fast-forwards it, or refuses if it has diverged.

A refusal just means local main has its own commits. Report it and don't force anything.

## 5. Report

Keep it short:
- the worktree removed
- local and origin branch deleted, or "origin already gone"
- services stopped
- main updated to `<short sha>`, or why it wasn't
- anything the user accepted losing, so it's on record
