# skills

My personal Claude Code skills.

| Skill | What it does | Source |
| --- | --- | --- |
| [brainless](skills/brainless) | `/brainless`: turn off the superpowers process gates for the session | Handmade |
| [cap](skills/cap) | `/cap`: commit and push in one shot | Handmade |
| [capm](skills/capm) | `/capm`: squash a small worktree change, push it straight to main, then finish-task | Handmade |
| [capr](skills/capr) | `/capr`: commit, push and open a PR/MR assigned to me, linked to the task's issue | Handmade |
| [capir](skills/capir) | `/capir`: create an issue for the change, then `/capr` against it | Handmade |
| [continue-elsewhere](skills/continue-elsewhere) | Write a handoff prompt to resume work on another machine | Handmade |
| [pb-pages-deploy](skills/pb-pages-deploy) | CI/CD for PocketBase + Bun SPA projects (GHCR, Tailscale VPS, Cloudflare Pages) | Handmade |
| [use-restic](skills/use-restic) | Add nightly restic backups (Postgres, SQLite, files) to Spaces, via an Ansible role or the CI deploy job | Handmade |
| [start-task](skills/start-task) | Start a task in a new `.claude/worktrees/<branch>` worktree with env files copied in | Handmade |
| [finish-task](skills/finish-task) | Remove the task worktree and its branches after checking the work landed on main | Handmade |
| [fixing-gitlab-issue](skills/fixing-gitlab-issue) | Implement a GitLab issue on a feature branch and summarize the change | Handmade |
| [monitoring-gitlab-pipeline](skills/monitoring-gitlab-pipeline) | Watch the branch's GitLab pipeline and notify when it finishes | Handmade |
| [agent-desktop](skills/agent-desktop) | Operate desktop apps through accessibility trees | [vercel-labs/agent-desktop](https://github.com/vercel-labs/agent-desktop) |
| [agent-desktop-macos](skills/agent-desktop-macos) | macOS guide for agent-desktop | [vercel-labs/agent-desktop](https://github.com/vercel-labs/agent-desktop) |
| [rex](skills/rex) | Drive the Rex terminal from the CLI | Rex CLI (`rex skill setup`) |

## Install

chezmoi clones this repo to `~/Repositories/earthpyy-skills` (through `.chezmoiexternal.toml` in the dotfiles repo) and symlinks a profile's whole skills folder to `skills/`:

```
~/.cloak/profiles/{personal,cdm}/skills -> ~/Repositories/earthpyy-skills/skills
```

To add a skill, create `skills/<name>/SKILL.md`, commit and push. Other machines get it on the next `chezmoi update`.

`skills/synced/` and `skills/.trash/` belong to claude.ai skill sync and are ignored by git.
