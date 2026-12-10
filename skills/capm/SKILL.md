---
name: capm
description: Like /cap, but lands the work directly on main with no MR/PR. From a task worktree or feature branch it squashes the branch's commits and uncommitted changes into one commit, rebases onto the latest origin/main, pushes to main, then runs finish-task to remove the worktree and branches. Use when the user runs /capm or says "push this straight to main", "skip the PR, it's tiny", "commit to main directly" or "no MR needed, just land it" while on a feature branch or in a worktree. On main it hands off to /cap. Not for work that needs review.
allowed-tools: [Bash, Skill, ExitWorktree, ToolSearch, AskUserQuestion]
---

# capm: commit and push to main

The user typed `/capm` because the change is too small to deserve an MR. Land it on main as one clean commit, then tidy up the worktree. Don't ask for confirmation along the way, except in the cases below where something looks wrong.

## 1. Read the state

- `git branch --show-current`, `git status`, `git diff HEAD`
- `git fetch origin`, then the default branch: `git symbolic-ref --short refs/remotes/origin/HEAD` (for example `origin/main`)
- `git log --oneline origin/<default>..HEAD`: the branch's own commits

Stop and redirect in these cases:
- **On the default branch already:** there's nothing to squash or clean up, so run the `cap` skill instead and stop following this one. Don't ask first.
- **Nothing to land** (no changes and no commits of its own): say so in one line and stop.

**Size check.** This shortcut skips review, so it's only meant for small changes. If the combined change (`git diff origin/<default>` plus any untracked files) touches more than about 10 files or 200 lines, or includes database migrations, CI config or dependency lockfiles, ask once: "This is bigger than a quick fix. Push straight to main anyway?" Stop on no.

## 2. Squash into one commit

Leave out anything that looks like a secret or local-only junk: `.env*`, key files, credentials, editor or OS cruft. Name anything you left out at the end.

```bash
git reset --soft $(git merge-base HEAD origin/<default>)   # fold the branch's commits back into staged changes
git add <files that belong to the work>
git commit -m "<title>"
```

The title follows the user's style:
- one short imperative sentence starting with a capital letter, such as `Fix typo in invoice footer` or `Bump axios to 1.7.9`
- a title only: no body, no `Co-authored-by`, no gitmoji, no `feat:`/`fix:` prefixes
- it describes the whole change, not just the last edit

## 3. Rebase and push

```bash
git rebase origin/<default>
git push origin HEAD:<default>
```

- **Rebase conflict:** run `git rebase --abort`, report the conflicting files and stop. Resolving conflicts in code that goes straight to main without review is a judgment call the user should make.
- **Push rejected because main moved in the meantime:** `git fetch origin`, rebase again and push once more. If it's rejected a second time, or rejected because the branch is protected, report the exact error and stop. Never force-push to main.
- **A pre-push or CI hook fails:** show the output and stop. Don't retry with `--no-verify`.

## 4. Clean up

The commit is now on origin's default branch, so the task is done. If the session is in a task worktree (the git dir contains `/worktrees/`), run the `finish-task` skill. Its checks will see the work as merged, and it will remove the worktree and the local and origin branches, then fast-forward main. On a plain feature branch with no worktree, skip finish-task and just say which branch is left to delete.

## Output

Keep it minimal: one line with the commit title and short sha pushed to `<default>`, then finish-task's short report. Add a line only to list files you left out or to report an error.
