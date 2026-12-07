#!/usr/bin/env bash
# Report whether the current worktree's branch is safe to delete.
# Run from inside the worktree. Prints key=value lines; doesn't change anything
# except fetching origin.
set -euo pipefail

wt="$(git rev-parse --show-toplevel)"
main_checkout="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
branch="$(git branch --show-current)"

if [ -z "$branch" ]; then
  echo "error=detached HEAD, no branch to finish"
  exit 0
fi

echo "worktree=$wt"
echo "main_checkout=$main_checkout"
echo "branch=$branch"

if [ "$wt" = "$main_checkout" ]; then
  echo "error=not inside a linked worktree"
  exit 0
fi

git fetch --quiet --prune origin
default="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')"
[ -n "$default" ] || default="$(git remote show origin | sed -n 's/.*HEAD branch: //p')"
base="origin/$default"
echo "default_branch=$default"
echo "head_sha=$(git rev-parse HEAD)"
echo "remote_url=$(git remote get-url origin)"

# local changes that would be lost with the worktree
echo "uncommitted_files=$(git status --porcelain | wc -l | tr -d ' ')"

# commits on the branch that aren't on the default branch
ahead="$(git rev-list --count "$base..HEAD")"
echo "commits_ahead=$ahead"

if git merge-base --is-ancestor HEAD "$base"; then
  echo "merged=yes"
else
  echo "merged=no"
fi

# '+' lines are commits whose patch isn't on the default branch (cherry-picks count as applied)
echo "unapplied_commits=$(git cherry "$base" HEAD | grep -c '^+' || true)"

if git ls-remote --exit-code --heads origin "$branch" >/dev/null 2>&1; then
  echo "remote_branch=yes"
  echo "unpushed_commits=$(git rev-list --count "origin/$branch..HEAD" 2>/dev/null || echo "$ahead")"
else
  echo "remote_branch=no"
  echo "unpushed_commits=$ahead"
fi
