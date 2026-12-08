---
name: fixing-gitlab-issue
description: Implements a GitLab issue in the current repo. Reads the issue and its attachments, sets up a worktree and feature branch through start-task (or reuses the current feature branch), implements the fix, builds and tests it, and stops with a summary of the changes so the user can decide what to do next. Use when the user runs /fixing-gitlab-issue or says things like "fix issue #123", "work on this GitLab issue", "implement <gitlab issue URL>" or "pick up ticket 45", whenever the issue lives on GitLab. It doesn't commit, push, open an MR or change issue labels.
argument-hint: <issue-number-or-url>
allowed-tools: [Bash, Read, Edit, Write, Glob, Grep, Agent, ToolSearch, EnterWorktree, mcp__gitlab__get_work_item]
---

# Fix GitLab Issue

Take a GitLab issue from "here's the ticket" to "here's the change, ready for you to look at". The user reviews the result and decides what happens next: commit, ask for changes, open an MR, or throw it away. So this skill ends with a summary, not with a question.

The user provided: $ARGUMENTS

## 1. Read the issue

- Project path: take it from `git remote get-url origin`. For `git@host:group/project.git` or `https://host/group/project.git`, the path is `group/project`.
- Issue number: if `$ARGUMENTS` is a URL, it's the number after `/-/issues/` or `/-/work_items/`. A URL also gives you the project path, which takes priority if it differs from the remote. If `$ARGUMENTS` is a plain number, use it as is. If it's empty, ask for it.
- Fetch the issue with `mcp__gitlab__get_work_item` (`full_path` = the project path, `iid` = the number). Load it with ToolSearch first if it isn't loaded yet.
- Show the user a short summary of the title and what the issue asks for, so they can catch a wrong issue number early.

Leave the issue's labels and status alone. The user moves cards on the board themselves.

## 2. Get into a worktree

Follow the `start-task` skill with this issue: read its SKILL.md and do its steps. On `main`/`master`, it creates a worktree at `.claude/worktrees/<iid>-<short-desc>` from the latest origin default branch, copies the env files in, and moves the session there. On a feature branch or inside a worktree, it reuses what you're on. The issue was already chosen when this skill was invoked, so don't ask whether to make a worktree. Just do it.

All later steps run inside that worktree.

## 3. Look at the attachments

Screenshots in the issue often carry the real requirement, such as the exact screen, the wrong value or the expected layout. Find every `/uploads/<hash>/<filename>` reference in the description and download each one through the API endpoint. The web URL doesn't accept a token.

```bash
TOKEN=$(jq -r '.env.GITLAB_PERSONAL_ACCESS_TOKEN' "$CLAUDE_CONFIG_DIR/settings.json")
curl -sS --header "PRIVATE-TOKEN: $TOKEN" \
  "https://<host>/api/v4/projects/<url-encoded-project-path-or-id>/uploads/<hash>/<filename>" \
  -o "<scratchpad>/<filename>"
```

Then view the images. Never print the token.

## 4. Implement

Explore the code, find the cause, and fix it. Keep the change focused on what the issue asks for. Unrelated refactors make the diff harder for the user to review. If the issue is ambiguous in a way that changes the implementation, ask instead of guessing.

## 5. Build and test

Work out which parts of the project you touched, then run their build and any relevant tests. Look for the commands in `Makefile`, `package.json` scripts, the Gradle/Maven wrapper, or the project's CLAUDE.md. If something fails because of your change, fix it and run it again. If it fails for an unrelated reason, such as a broken environment or a test that was already failing, don't chase it. Note it in the summary.

## 6. Summarize and stop

End with a concise summary. Don't ask whether to commit or push. The user will say what's next.

- **Issue:** `#<iid> <title>`, plus the branch and worktree path (created or reused)
- **What changed:** a short list by file or area, saying what changed and why
- **Build/tests:** what you ran and the result, including anything you couldn't run
- **Open points:** assumptions you made, parts of the issue you didn't cover, or anything worth checking by hand (for example, a screen to click through)

Leave the changes uncommitted in the working tree.

## 7. Open the diff in tuicr

When running in Rex (`$REX_BLOCK` is set), after the summary, open the uncommitted diff in tuicr in a split to the right of your pane, started in the worktree. First close any earlier pane labeled `tuicr` in your window, so only one stays open:

```sh
win=$(rex block inspect "$REX_BLOCK" --json | jq -r .block.window_id)
rex block ls --json | jq -r --arg w "$win" '.blocks[] | select(.label=="tuicr" and .window_id==$w) | .block_id' | xargs -n1 rex block close
rex split -b "$REX_BLOCK" --split=right --focus=false --label tuicr --cwd "<worktree-path>" --shell=none -- "$HOME/.local/bin/tuicr" -w
```

Outside Rex, skip this step.
