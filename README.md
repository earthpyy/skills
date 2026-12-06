# skills

My personal Claude Code skills.

| Skill | What it does |
| --- | --- |
| [brainless](skills/brainless) | `/brainless`: turn off the superpowers process gates for the session |
| [cap](skills/cap) | `/cap`: commit and push in one shot |
| [continue-elsewhere](skills/continue-elsewhere) | Write a handoff prompt to resume work on another machine |
| [pb-pages-deploy](skills/pb-pages-deploy) | CI/CD for PocketBase + Bun SPA projects (GHCR, Tailscale VPS, Cloudflare Pages) |

## Install

chezmoi clones this repo to `~/Repositories/earthpyy-skills` (see `.chezmoiexternal.toml` in the dotfiles repo). Each skill is symlinked into a Claude profile's skills folder:

```sh
for p in personal cdm; do
  for s in ~/Repositories/earthpyy-skills/skills/*/; do
    ln -sfn "${s%/}" ~/.cloak/profiles/$p/skills/"$(basename "$s")"
  done
done
```

The profile skills folders live in Dropbox, so the symlinks sync to every machine. Each machine only needs the clone at the same path.
