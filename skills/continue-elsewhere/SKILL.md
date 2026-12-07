---
name: continue-elsewhere
description: Writes a self-contained handoff prompt so a fresh Claude session on another machine can resume the current implementation exactly where this one stopped. It first makes sure every change is committed and pushed (offering /cap), then works out real progress against the ~/.superpowers spec and plan and captures decisions, gotchas and next steps. Use when the user runs /continue-elsewhere or says things like "give me a handoff prompt", "I'm switching to my other laptop", "write something I can paste on the other machine", "let me pick this up at home" or "wrap up so I can continue elsewhere". Not for summarizing a session for a human reader, and not for handing work to a subagent in this same session.
---

# continue-elsewhere

Produce a handoff prompt so the user can resume the current implementation in a brand-new Claude session on another machine.

The reader of the prompt is a fresh session with **zero context**: it has never seen this conversation. It will have the same repo (at the same `~`-relative path) and the same `~/.superpowers/specs/` and `~/.superpowers/plans/` files (synced). It will **not** have anything that only exists on this machine: uncommitted changes, unpushed commits, local branches, running services, scratch files, or this conversation. Everything the next session needs that isn't in git or `~/.superpowers` must be in the prompt.

## Step 1: Make sure the code will actually be there

For every repo touched in this session (usually one, sometimes more):

```bash
git -C <repo> status --short
git -C <repo> branch --show-current
git -C <repo> rev-parse --abbrev-ref --symbolic-full-name @{u}   # fails if no upstream
git -C <repo> log --oneline @{u}..HEAD                            # unpushed commits
git -C <repo> remote get-url origin
```

- **Uncommitted changes** (tracked or untracked files that belong to the work): list them and ask the user whether to run `/cap` (commit and push). If yes, invoke the `cap` skill. If no, carry on, but put a prominent warning at the top of the prompt listing what will be missing on the target machine.
- **Clean tree but unpushed commits, or no upstream**: ask whether to push (`git push`, or `git push -u origin <branch>` if there's no upstream). If they decline, use the same warning.
- Ask before you commit or push anything. The user doesn't want automatic commits, and a handoff isn't a reason to make an exception. If you ask once about all the repos together, it's one interruption instead of several.

Ignore files that clearly aren't part of the work (editor junk, `.env`), but mention any untracked file that looks like it matters (new source files, migrations).

After this, record the final branch name and `git rev-parse --short HEAD` for each repo; the prompt uses them so the target can confirm it's on the same commit.

## Step 2: Work out where things actually stand

Find the spec and plan in use this session (look for paths under `~/.superpowers/specs/` and `~/.superpowers/plans/` mentioned or read earlier). Re-read the plan now.

Determine progress from **evidence, not checkboxes**. The user doesn't tick plan checkboxes, so they're unreliable. Compare the plan's tasks against what the conversation shows was done, the git log on the branch, and the diff against the base branch. For each task, classify it as done, partially done (say which steps are left), or not started. If a task was done differently from how the plan describes it, say so.

Then collect what the next session can't learn from the spec, plan, or code:

- **Decisions**: choices made in conversation that deviate from or refine the spec/plan (e.g. "user decided to keep the old enum value for backwards compat", "skip Task 7, out of scope"). These matter most, because without them the next session will faithfully redo the plan as written and undo the user's decisions.
- **Gotchas**: things that cost time here and would cost time again (a flaky test, a command that needs a specific flag, a misleading error and its real cause, a service that must be running).
- **Open questions / blockers**: anything waiting on the user.
- **Execution mode**: how the plan was being executed (e.g. `superpowers:subagent-driven-development` or `superpowers:executing-plans`), so the next session resumes the same way.

If there's no superpowers spec/plan (ad-hoc work), still produce a handoff: state the goal in a few sentences, what's done, what's left as a concrete next-step list, plus decisions and gotchas. The prompt then has to carry more of the context itself.

## Step 3: Clean up local services

If you started any services in this session (dev servers, containers, `supabase start`, etc.), stop them now, since the user is leaving this machine. Leave services that were already running before the session alone. Mention in your reply what you stopped.

## Step 4: Write the prompt

Output the prompt as a **single fenced code block** in chat so it copies cleanly. If the prompt itself contains triple backticks, wrap it in a four-backtick fence. Don't save it to a file or the clipboard.

Use `~`-relative paths everywhere (`~/projects/foo`, `~/.superpowers/plans/...`), never `/Users/<name>/...`, since the username or home path may differ. Never include secrets: refer to env vars by name only.

Write it in the second person to the next Claude session. Use this template, dropping sections that would be empty:

````markdown
I'm continuing an implementation started on another machine. Resume it from where it left off.

## Repo
- Path: `~/<path>` (remote: `<origin url>`)
- Branch: `<branch>`, expected HEAD: `<short sha>`
- First: `cd ~/<path> && git fetch && git checkout <branch> && git pull`, then confirm HEAD is `<short sha>`. If it isn't, or the path or the spec/plan files below are missing, stop and tell me before doing anything else.

> ⚠️ (only if the user declined to commit/push) Not on the remote: <files / commits>. Ask me how to proceed before touching these areas.

## Context
- Spec: `~/.superpowers/specs/<file>`
- Plan: `~/.superpowers/plans/<file>`
Read both fully before doing anything. Plan checkboxes are NOT up to date: use the progress below instead.

<1–3 sentence summary of the goal>

## Progress
- Done: Task 1 (<name>), Task 2 (<name>), ...
- In progress: Task N (<name>): steps X–Y done, remaining: <...>
- Not started: Task N+1 ... Task M
- Deviations from the plan: <...>

## Decisions made (override the spec/plan where they conflict)
- <decision and the reason>

## Gotchas
- <...>

## Open questions
- <...>

## How to continue
Resume using <execution skill> starting at Task N, step X. <Any instruction on cadence, e.g. pause for review after each task, if that's how the user was working.>
````

Keep it tight: the spec and plan carry the detail, and the prompt carries the delta. Don't paste plan content into it.

After the code block, add one line noting anything the user should do on this machine first (e.g. "pushed via /cap", or "you declined to push, so the target won't have X").
