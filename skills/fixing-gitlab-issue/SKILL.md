---
name: fixing-gitlab-issue
description: Implements a GitLab issue in the current repo. Reads the issue and its attachments, makes sure you're on a feature branch (creating one from the latest main if you're on main/master), implements the fix, builds and tests it, and stops with a summary of the changes so the user can decide what to do next. Use when the user runs /fixing-gitlab-issue or says things like "fix issue #123", "work on this GitLab issue", "implement <gitlab issue URL>" or "pick up ticket 45", whenever the issue lives on GitLab. It doesn't commit, push, open an MR or change issue labels.
argument-hint: <issue-number-or-url>
allowed-tools: [Bash, Read, Edit, Write, Glob, Grep, Agent, ToolSearch, mcp__gitlab__get_work_item]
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

## 2. Get onto a feature branch

Check `git branch --show-current`.

- **On `main` or `master`:** create a feature branch from the latest default branch.
  - If `git status --porcelain` shows uncommitted changes, stop and ask what to do with them. Carrying unknown edits into the new branch, or losing them, would both be bad.
  - `git fetch origin`, then `git checkout -b <iid>-<short-desc> origin/<default-branch>`. Name it in lowercase with hyphens, at most 60 characters, for example `123-fix-invoice-total-rounding`.
  - Don't push it. Nothing goes to the remote until the user decides.
- **On any other branch:** the user is already on a feature branch, so keep using it as it is, even if its name doesn't match the issue number. Don't fetch, rebase or create anything. Say which branch you're using.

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

- **Issue:** `#<iid> <title>` and the branch you're on (created or reused)
- **What changed:** a short list by file or area, saying what changed and why
- **Build/tests:** what you ran and the result, including anything you couldn't run
- **Open points:** assumptions you made, parts of the issue you didn't cover, or anything worth checking by hand (for example, a screen to click through)

Leave the changes uncommitted in the working tree.
