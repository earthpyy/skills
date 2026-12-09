#!/usr/bin/env bash
# Create a worktree at <repo>/.claude/worktrees/<branch> and copy local-only
# (gitignored) env files into it.
#
#   create-worktree.sh <branch>           new branch from the latest origin/<default>
#   create-worktree.sh --resume <branch>  open an existing local or origin branch
#
# Exit 2 means the branch already exists (rerun with --resume to open it).
# Progress goes to stderr; the last stdout line is the worktree path.
set -euo pipefail

resume=0
if [ "${1:-}" = "--resume" ]; then resume=1; shift; fi
branch="${1:?usage: create-worktree.sh [--resume] <branch-name>}"

root="$(git rev-parse --show-toplevel)"
cd "$root"
git fetch --quiet origin

has_local=0; has_remote=0
git show-ref --verify --quiet "refs/heads/$branch" && has_local=1
git show-ref --verify --quiet "refs/remotes/origin/$branch" && has_remote=1

wt="$root/.claude/worktrees/$branch"
if [ -e "$wt" ]; then
  echo "error: $wt already exists" >&2
  exit 1
fi

# keep worktrees out of the main checkout's git status, locally only
if ! git check-ignore -q ".claude/worktrees/x" 2>/dev/null; then
  echo ".claude/worktrees/" >> "$(git rev-parse --git-common-dir)/info/exclude"
fi

if [ "$resume" = 1 ]; then
  if [ "$has_local" = 1 ]; then
    git worktree add --quiet "$wt" "$branch" >&2
    echo "opened existing local branch $branch" >&2
  elif [ "$has_remote" = 1 ]; then
    git worktree add --quiet --track -b "$branch" "$wt" "origin/$branch" >&2
    echo "opened origin/$branch" >&2
  else
    echo "error: branch '$branch' not found locally or on origin" >&2
    exit 1
  fi
else
  if [ "$has_local" = 1 ] || [ "$has_remote" = 1 ]; then
    where=$([ "$has_local" = 1 ] && echo locally || echo "on origin")
    echo "error: branch '$branch' already exists $where (use --resume to open it)" >&2
    exit 2
  fi
  default="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')"
  [ -n "$default" ] || default="$(git remote show origin | sed -n 's/.*HEAD branch: //p')"
  git worktree add --quiet --no-track -b "$branch" "$wt" "origin/$default" >&2
  echo "base: origin/$default" >&2
fi

env_globs=('.env' '.env.*' '**/.env' '**/.env.*'
  '.envrc' '**/.envrc' '.dev.vars' '**/.dev.vars'
  '.claude/settings.local.json')

# env files committed to the repo come with the checkout; say so, so nobody
# copies them in by hand
while IFS= read -r f; do
  echo "tracked (already in worktree): $f" >&2
done < <(git -C "$wt" ls-files -- "${env_globs[@]}")

# copy gitignored local files that a fresh worktree won't have
copied=0
while IFS= read -r f; do
  case "$f" in
    .claude/worktrees/*|node_modules/*|*/node_modules/*) continue ;;
  esac
  mkdir -p "$wt/$(dirname "$f")"
  cp -p "$f" "$wt/$f"
  echo "copied: $f" >&2
  copied=$((copied + 1))
done < <(git ls-files --others --ignored --exclude-standard -- "${env_globs[@]}")
echo "copied $copied local file(s)" >&2

echo "$wt"
