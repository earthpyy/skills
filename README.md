# skills

My personal Claude Code skills.

| Skill | What it does |
| --- | --- |
| [brainless](skills/brainless) | `/brainless`: turn off the superpowers process gates for the session |
| [cap](skills/cap) | `/cap`: commit and push in one shot |
| [continue-elsewhere](skills/continue-elsewhere) | Write a handoff prompt to resume work on another machine |
| [pb-pages-deploy](skills/pb-pages-deploy) | CI/CD for PocketBase + Bun SPA projects (GHCR, Tailscale VPS, Cloudflare Pages) |
| [agent-desktop](skills/agent-desktop), [agent-desktop-macos](skills/agent-desktop-macos) | Vendored from the agent-desktop CLI |
| [rex](skills/rex) | Stub installed by `rex skill setup` |

## Install

chezmoi clones this repo to `~/Repositories/earthpyy-skills` (through `.chezmoiexternal.toml` in the dotfiles repo) and symlinks a profile's whole skills folder to `skills/`:

```
~/.cloak/profiles/personal/skills -> ~/Repositories/earthpyy-skills/skills
```

To add a skill, create `skills/<name>/SKILL.md`, commit and push. Other machines get it on the next `chezmoi update`.

`skills/synced/` and `skills/.trash/` belong to claude.ai skill sync and are ignored by git.
