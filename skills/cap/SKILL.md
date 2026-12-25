---
name: cap
description: Commit and push in one shot with no confirmation prompts. Fast-forwards the local branch to its upstream, stages the working-tree changes, writes one commit in the user's message style, then pushes to the remote (setting upstream if needed). Use when the user runs /cap or asks for "commit and push", "cap it", or "commit & push this", and when another skill such as continue-elsewhere hands off to it after the user agreed to push. Don't use it for a commit-only request (use /commit) or for opening a PR (use commit-push-pr).
allowed-tools: Bash(git add:*), Bash(git status:*), Bash(git commit:*), Bash(git diff:*), Bash(git branch:*), Bash(git log:*), Bash(git push:*), Bash(git fetch:*), Bash(git merge --ff-only:*), Bash(git rev-parse:*)
---

# cap

Commit **a**nd **p**ush. The user typed `/cap` because they've already decided, so asking "shall I commit?" or "push now?" only gets in their way. Go straight through the steps.

## Steps

1. **Read the state** in one go:
   - `git status`
   - `git diff HEAD`, covering both staged and unstaged changes
   - `git branch --show-current`

2. **Fast-forward the local branch** before committing, so new remote commits (such as ones CI pushed) don't get the push rejected: `git fetch`, then `git merge --ff-only @{u}`. Uncommitted changes can stay in place. Skip this if the branch has no upstream.

3. **Stage** the changes that belong to the work. Leave out anything that looks like a secret or local-only junk: `.env*`, key files, credentials, editor or OS cruft. If you leave something out, say so in one line at the end, so the user knows it isn't on the remote.

4. **Commit once**, using the user's message style:
   - one short imperative sentence, starting with a capital letter, such as `Add info popover for queue number column` or `Fix invalid perm`
   - a title only: no body, no `Co-authored-by`, no gitmoji, no conventional-commit prefix (`feat:`, `fix:` …)
   - no need to read `git log` for the style, because this is it

   If the diff spans several unrelated changes, still make one commit and write a title that covers the main change.

5. **Push** with `git push`. If the branch has no upstream, use `git push -u origin <branch>`.

## When something fails

Stop and report the exact error. Don't work around it:

- If the fast-forward fails, stop before committing. Either local commits have diverged from the remote, or incoming commits touch files with uncommitted changes. Say which, and don't stash, merge or rebase on your own.
- If the push is still rejected as non-fast-forward, don't force-push and don't pull or rebase on your own. Tell the user that the remote has new commits.
- If a hook fails, show the hook's output and leave the commit or push undone. Don't retry with `--no-verify`.
- If there is nothing to commit, say so in one line. If commits are ahead of upstream, push them anyway, because that is still what `/cap` means.

## Output

Keep it minimal: the tool calls, then one line with the commit title and the branch it was pushed to. Add a second line only to list files you left out or to report an error.
