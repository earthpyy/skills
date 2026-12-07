---
name: capir
description: Like /capr, but first creates a new issue (GitLab or GitHub) that describes the change, assigned to the user, and then commits, pushes and opens a PR/MR that says `Related to` that new issue. Use when the user runs /capir or says "make an issue for this and open an MR", "file a ticket and PR this", "create an issue then cap and PR" or "I need an issue to track this change". Use it when the work wasn't started from an issue. If it was, /capr already links that issue.
allowed-tools: [Bash, Skill, ToolSearch, mcp__gitlab__create_issue, mcp__gitlab__get_user, mcp__gitlab__create_merge_request]
---

# capir: create an issue, then capr

Some work starts without a ticket, but the team still tracks changes through issues. Create an issue that describes the change after the fact, then open the PR/MR against it. Go straight through without asking for confirmation, except in the one case below.

## 1. Check the starting point

- If you're on the default branch, stop with the same message `/capr` gives: use /start-task or /cap. Creating an issue first would leave an orphan ticket.
- If there's nothing to ship (a clean tree and no commits ahead of `origin/<default>`), say so and stop before creating anything.
- If the work already has an issue, because the branch has a number prefix or this session worked from one, ask whether to create a new issue anyway or just run `/capr` with the existing one. Two issues for one change is usually a mistake.

## 2. Create the issue

Base it on the diff (`git diff origin/<default>` plus uncommitted changes) and what was discussed in the session.

- **Title:** the problem or goal, in English, readable by someone who hasn't seen the code. For example "Invoice total rounds to the wrong satang". Avoid implementation-speak such as "Change round() to HALF_UP".
- **Description:** two short parts.

  ```markdown
  ## Why
  <1–3 sentences: the problem, or the need that prompted the change>

  ## What
  - <the change, in 2–4 bullets>
  ```

- **Assignee:** the user. Don't add labels.

On **GitLab**, call `mcp__gitlab__create_issue` with `project_id` set to the project path from `git remote get-url origin`, the `title`, the `description`, and `assignee_ids` set to the id from `mcp__gitlab__get_user` called with no arguments. On **GitHub**, run `gh issue create --title "<title>" --body "<description>" --assignee @me`.

Note the new issue number and URL.

## 3. Run capr with it

Invoke the `capr` skill with the new issue as its argument, for example `#45`. It commits, pushes, opens the PR/MR with `Related to #45`, and opens the PR/MR in the browser.

If capr fails after the issue was created, for example because the push was rejected, report it and include the issue URL. The issue still exists and can be reused with `/capr #<n>` once the problem is fixed. Don't delete it.

## Output

One line for the issue (`Issue #<n>: <title> → <url>`), followed by capr's one-line PR/MR report.
