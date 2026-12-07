---
name: capr
description: Commit, push, and open a pull request (GitHub) or merge request (GitLab) in one go, assigned to the user. On GitLab the source branch is set to be deleted on merge. If the task came from an issue (an issue-number prefix on the branch, an issue mentioned earlier in the session, or an explicit `#123` argument), the PR/MR says `Related to #<n>`, never an auto-closing keyword. It opens the result in the browser. Use when the user runs /capr or says "commit, push and open a PR", "cap and make an MR", "ship this for review" or "open a merge request for this branch". Not for pushing straight to main (/capm) or for push-only (/cap).
argument-hint: "[#issue | issue URL]"
allowed-tools: [Bash, ToolSearch, mcp__gitlab__create_merge_request, mcp__gitlab__get_user]
---

# capr: commit, push, open PR/MR

The user typed `/capr` because they want the change up for review right now, so go straight through without asking for confirmation.

The user provided: $ARGUMENTS

## 1. Read the state

- `git branch --show-current`, `git status`, `git diff HEAD`
- `git fetch origin`, then find the default branch with `git symbolic-ref --short refs/remotes/origin/HEAD`
- the origin URL from `git remote get-url origin`, which says which forge this is: `github.com` means GitHub, and anything else (such as `gitlab.c0d1um.io`) means GitLab

**If you're on the default branch,** stop and say: "You're on <default>, so there's nothing to open a PR from. Use /start-task to branch, or /cap to push directly." Committing to main and then opening a PR from main can't work.

## 2. Commit (if there's anything uncommitted)

Same rules as `/cap`:
- Stage the work, but leave out `.env*`, keys, credentials and editor or OS cruft. Name anything you left out at the end.
- Write one commit whose title is a short imperative sentence starting with a capital letter.
- Title only: no body, no `Co-authored-by`, no gitmoji, no `feat:` prefixes.
- Never put `Fix #`, `Closes #` or any other auto-closing keyword in the commit. The user closes issues themselves.

If the tree is clean but the branch has commits that aren't on main, skip committing. If there's nothing at all, say so and stop.

## 3. Push

`git push -u origin <branch>`. If the push is rejected, report the exact error. Never force-push, and never use `--no-verify`.

## 4. Check for an existing PR/MR

If one is already open for this branch, the push has updated it. Report its URL, open it in the browser and stop. A second PR for the same branch would only confuse reviewers.

- **GitHub:** `gh pr list --head <branch> --state open --json url -q '.[0].url'`
- **GitLab:** `curl -sS --header "PRIVATE-TOKEN: $TOKEN" "https://<host>/api/v4/projects/<url-encoded-path>/merge_requests?source_branch=<branch>&state=opened"`, with `TOKEN=$(jq -r '.env.GITLAB_PERSONAL_ACCESS_TOKEN' "$CLAUDE_CONFIG_DIR/settings.json")`. Never print the token.

## 5. Find the related issue

Use the first of these that applies:
1. `$ARGUMENTS`: a `#123` or an issue URL
2. a leading number on the branch name, such as `123-fix-rounding` (start-task names branches this way)
3. an issue this session worked on, for example through fixing-gitlab-issue or a URL the user pasted

If none applies, there's no issue reference. Don't guess.

## 6. Open the PR/MR

**Title:** the commit title if there's one commit. Otherwise write one title in the same style that covers the whole branch. Never use auto-closing keywords.

**Description:**

```markdown
- <what changed and why: 2–5 short bullets drawn from the diff and the conversation>

Related to #<n>
```

Leave out the `Related to` line when there's no issue. Write "Related to", never "Closes", "Fixes" or "Resolves", because the user doesn't want issues auto-closed on merge.

**GitHub:**
```bash
gh pr create --base <default> --head <branch> --title "<title>" --body "<description>" --assignee @me
```

**GitLab:** call `mcp__gitlab__create_merge_request` with:
- `project_id`: the project path
- `source_branch` and `target_branch`: the branch, and the default branch
- `title` and `description`
- `assignee_ids`: the user's id, from `mcp__gitlab__get_user` with no arguments, which returns the authenticated user
- `remove_source_branch: true`

Load these tools with ToolSearch first if needed.

## 7. Open it

Run `open "<url>"`, then report in one line: `<PR|MR> !<n>/#<n>: <title> → <url>`, plus `Related to #<issue>` if there is one. Add a line only for files you left out.
