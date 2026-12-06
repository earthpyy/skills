---
name: cap
description: Use when the user runs /cap — commit-and-push. Stage changes, create a single git commit (same flow as /commit), then push to the remote. No confirmation prompts.
allowed-tools: Bash(git add:*), Bash(git status:*), Bash(git commit:*), Bash(git diff:*), Bash(git branch:*), Bash(git log:*), Bash(git push:*)
---

# cap

Commit **a**nd **p**ush in one shot — no confirmation needed.

## Your task

1. Gather context:
   - `git status`
   - `git diff HEAD` (staged and unstaged changes)
   - `git branch --show-current`
   - `git log --oneline -10`

2. Create a single git commit from the changes, exactly as the `/commit` skill does. Follow the user's commit-message style: short imperative sentence, title only, first character uppercase. No description body, no co-authored-by, no gitmoji, no conventional-commit prefixes.

3. Push to the remote with `git push`. If the current branch has no upstream, use `git push -u origin <current-branch>`.

Do **not** ask for confirmation at any step. Stage, commit, and push directly. Do not use any other tools or send any other text besides these tool calls — unless a command fails, in which case report the error.
