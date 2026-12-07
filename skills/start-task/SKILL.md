---
name: start-task
description: Starts a new feature or bug-fix task in its own git worktree. It names a short kebab-case branch from the request (prefixed with the issue number if there is one), creates the worktree at `.claude/worktrees/<branch>` from the latest origin default branch, copies gitignored env files in, and moves the session into it. Use when the user runs /start-task, says "start a new task", "new worktree for X", "spin up a worktree", or answers yes when asked whether to create a worktree for a feature or fix. Other skills such as fixing-gitlab-issue use it for their branch step. Not for simple questions or few-line edits.
argument-hint: <what to do, or issue number/URL>
allowed-tools: [Bash, EnterWorktree, ToolSearch, mcp__gitlab__get_work_item]
---

# Start task in a worktree

Each task gets its own worktree, so parallel work never collides and the main checkout stays clean. Make the worktree, move the session into it, and then do the work there.

The user provided: $ARGUMENTS

## 1. Check whether a new worktree is needed

Run `git branch --show-current` and `git rev-parse --git-dir`.

- **Already on a feature branch, or already inside a worktree** (the git dir path contains `/worktrees/`): keep working where you are. Say which branch you're reusing and skip the rest of this skill. The user is mid-task, and a second worktree would split the work.
- **Not in a git repo:** say so and stop.
- **On the default branch (`main`/`master`):** continue.

## 2. Name the branch

Use the format `[<issue>-]<short-desc>`, for example `123-fix-invoice-rounding` or `add-csv-export`.

- **Issue number:** if the request has a GitLab or GitHub issue number or URL, prefix it.
  - GitLab: fetch the title with `mcp__gitlab__get_work_item` (`full_path` from the origin remote or the URL, `iid` = the number).
  - GitHub: `gh issue view <n> --json title -q .title`.
  - Build the description from the title, not just the number. The title says what the branch is for.
- **Description:** describe what is being done, in 2–5 words.
  - Write it in English and kebab-case, using lowercase letters, digits and hyphens.
  - If the title or request is in Thai or another language, translate the meaning. Don't transliterate.
  - Keep the whole name at 50 characters or less.
  - Leave out filler such as `feature-`, `task-` or `update-the-`.

If the request is too vague to name, such as "start a task", ask what the task is. Don't create `misc-work`.

## 3. Create the worktree

```bash
<this-skill-dir>/scripts/create-worktree.sh <branch>
```

The script does the following:
- fetches origin
- branches from `origin/<default>`, so the work starts from what's actually merged rather than from a stale local main
- creates `.claude/worktrees/<branch>`
- adds `.claude/worktrees/` to the repo's local `.git/info/exclude`
- copies gitignored `.env*` and `.claude/settings.local.json` files, because a fresh worktree has none and the app wouldn't run without them

It prints the worktree path on its last line. If it fails, for example because the branch already exists, report the error and ask. Don't pick a different name on your own.

## 4. Move the session into it

Call `EnterWorktree` with `path` set to the printed path. Load it with ToolSearch if it isn't loaded yet. This switches the whole session, not just one shell, so every later edit and command runs in the worktree.

Then report in one line: `Worktree ready: <branch> (from origin/<default>, copied N env files)`, and carry on with the task itself, if one was given, inside the worktree.

Don't push the branch. Leave that to the user or a later step such as `/cap`.
