#!/usr/bin/env bash
# Create a worktree at <repo>/.claude/worktrees/<branch> on a new branch from the
# latest origin/<default-branch>, then copy local-only (gitignored) env files into it.
# Usage: create-worktree.sh <branch-name>
# Prints the worktree path on the last line.
set -euo pipefail

branch="${1:?usage: create-worktree.sh <branch-name>}"
root="$(git rev-parse --show-toplevel)"
cd "$root"

if git show-ref --verify --quiet "refs/heads/$branch"; then
  echo "error: branch '$branch' already exists" >&2
  exit 1
fi

git fetch --quiet origin
default="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')"
if [ -z "$default" ]; then
  default="$(git remote show origin | sed -n 's/.*HEAD branch: //p')"
fi

wt="$root/.claude/worktrees/$branch"
if [ -e "$wt" ]; then
  echo "error: $wt already exists" >&2
  exit 1
fi

# keep worktrees out of the main checkout's git status, locally only
exclude="$(git rev-parse --git-common-dir)/info/exclude"
if ! git check-ignore -q ".claude/worktrees/x" 2>/dev/null; then
  mkdir -p "$(dirname "$exclude")"
  echo ".claude/worktrees/" >> "$exclude"
fi

git worktree add --quiet --no-track -b "$branch" "$wt" "origin/$default" >&2

# copy gitignored local files that a fresh worktree won't have
copied=0
while IFS= read -r f; do
  case "$f" in
    .claude/worktrees/*|*/node_modules/*|node_modules/*) continue ;;
  esac
  mkdir -p "$wt/$(dirname "$f")"
  cp -p "$f" "$wt/$f"
  echo "copied: $f" >&2
  copied=$((copied + 1))
done < <(git ls-files --others --ignored --exclude-standard -- \
  '.env' '.env.*' '**/.env' '**/.env.*' '.claude/settings.local.json')

echo "base: origin/$default, copied $copied local file(s)" >&2
echo "$wt"
