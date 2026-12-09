---
name: start-task
description: Starts a feature or bug-fix task in its own git worktree. It names a short English kebab-case branch from the request (prefixed with the issue number when there is one), creates `.claude/worktrees/<branch>` from the latest origin default branch, copies gitignored env files in, and moves the session there. It can also reopen an existing branch in a worktree. Use when the user runs /start-task, says "start a new task", "new worktree for X", "spin up a worktree for issue 42", "continue branch X in a worktree", or says yes after being asked whether to use a worktree for a feature or fix. fixing-gitlab-issue uses it for its branch step. Not for questions or few-line edits.
argument-hint: <what to do | issue number/URL | existing branch>
allowed-tools: [Bash, EnterWorktree, ToolSearch, AskUserQuestion, mcp__gitlab__get_work_item]
---

# Start task in a worktree

Each task gets its own worktree, so parallel tasks never step on each other and the main checkout stays clean on the default branch. This skill only sets things up. Once the session is inside the worktree, carry on with the task itself.

The user provided: $ARGUMENTS

## 1. Decide whether a new worktree is needed

Run `git branch --show-current` and `git rev-parse --git-dir`.

- **Already inside a worktree** (the git dir contains `/worktrees/`) **or on a feature branch:** keep working there. Say which branch you're on and skip the rest of this skill. The user is mid-task, and splitting the work across two worktrees causes confusion.
- **Not a git repo:** say so and stop.
- **On the default branch (`main`/`master`):** continue.

If the main checkout has uncommitted changes, the user may have started on this task before deciding to use a worktree. Look at `git status --short`. If the changes look related to the task, ask whether to bring them along. If they say yes, `git stash push -u` here before step 3 and `git stash pop` inside the worktree after step 4. Otherwise leave them where they are, because they may belong to something else.

## 2. Name the branch

The format is `[<issue>-]<short-desc>`, for example `123-fix-invoice-rounding` or `add-csv-export`.

- **Issue number or URL:** prefix the number, and base the description on the issue title, since the title says what the work is.
  - GitLab: `mcp__gitlab__get_work_item` with `full_path` (from the origin remote or the URL) and `iid`
  - GitHub: `gh issue view <n> --json title -q .title`
- **Description:** what is being done, in 2–5 words. Use English, lowercase letters, digits and hyphens. Translate Thai or any other language by meaning rather than transliterating. Keep the whole name to 50 characters or less. Drop filler such as `feature-`, `task-` or `the`.
- **The user named an existing branch** ("continue `add-csv-export`"): use that name and go to step 3 with `--resume`.

If the request is too vague to name, ask what the task is rather than inventing something like `misc-work`.

## 3. Create the worktree

Run the script from the skill's base directory:

```bash
<skill-base-dir>/scripts/create-worktree.sh <branch>            # new task
<skill-base-dir>/scripts/create-worktree.sh --resume <branch>   # existing branch
```

The script does the following:
- fetches origin
- branches from `origin/<default>`, so the task starts from what is actually merged rather than from a stale local main
- creates `.claude/worktrees/<branch>`
- keeps that folder out of `git status` through `.git/info/exclude`
- copies the gitignored `.env*`, `.envrc`, `.dev.vars` and `.claude/settings.local.json` files, because a fresh worktree has none and the app won't run without them

The last line it prints is the worktree path. Its stderr lists every env file: `copied:` for gitignored ones it copied, `tracked (already in worktree):` for ones committed to the repo, which the checkout already brought along.

Don't copy env files into the worktree by hand afterwards. If the script didn't mention a file, either it doesn't exist in the main checkout or it doesn't match the patterns; check with `ls` on an absolute path before doing anything. A hand copy with a relative path lands in whatever subdirectory the shell happens to be in (e.g. `django/.env` instead of `.env`) and shows up as an untracked file.

- **Exit code 2:** the branch already exists, locally or on origin. Usually that means the task was started before, perhaps on another machine. Ask whether to reopen it with `--resume` or to choose a different name. Don't rename it silently.
- **Any other failure:** report the error and stop.

## 4. Move the session in

Call `EnterWorktree` with `path` set to the printed path. Load it with ToolSearch first if needed. This moves the whole session, so every later edit, build and command runs in the worktree rather than in the main checkout.

Once inside, the session is isolated to the worktree and the harness refuses git commands it can't verify stay there. Keep git commands plain and separate:

- Don't chain `cd` with git (`cd .. && git status`), and don't mix git into long `;`/`&&` pipelines. Run each git command on its own.
- The shell's working directory persists between commands, so after `cd`-ing into a subproject (e.g. `django/`) use absolute paths for file operations, or `cd` back to the worktree root in its own command first.

Report in one line, for example: `Worktree ready: 123-fix-invoice-rounding (from origin/main, 2 env files copied)`. Then go on with the task. Dependencies such as `node_modules` aren't shared between worktrees, so install them the first time you need to build or run something.

Don't push the branch. Pushing is up to the user or `/cap`.
