---
name: pushover-notify
description: Sends a push notification to the user's phone through Pushover, in place of the built-in PushNotification tool. Use only when the user explicitly asks for Pushover, for example "/pushover-notify", "pushover me when the tests finish", "send it via pushover", "notify my phone with pushover", or when another instruction says to notify through Pushover. Not for ordinary "notify me" or "ping me" requests that don't mention Pushover; those use the built-in PushNotification tool.
allowed-tools: [Bash]
---

# Pushover notification

The user wants a notification on their phone through their own Pushover account instead of Claude's built-in push. Send it with the bundled script, which reads the credentials from the environment and posts to the Pushover API.

## When it applies

Only when the user names Pushover (or invokes this skill). A plain "let me know when it's done" still goes through the built-in PushNotification tool. Once the user has asked for Pushover for a task (for example "pushover me when the build finishes"), use it for that task's notifications, including ones sent later after a background job wakes you.

## Send

```bash
"$CLAUDE_CONFIG_DIR/skills/pushover-notify/scripts/send.sh" [-t title] [-p priority] [-u url] [-l url_title] [-s sound] "message"
```

If `$CLAUDE_CONFIG_DIR` is unset, use the `scripts/send.sh` next to this SKILL.md.

- **Message**: one or two short lines a person can read on a lock screen. Lead with the outcome ("Tests passed: 142/142", "Pipeline failed on lint"), not with what you did.
- **Title**: leave `-t` off. The script uses the Rex session name, falling back to the git repo or directory name, so the user can tell which session pinged them. Pass `-t` only when the user asks for a specific title.
- **Priority** (`-p`): leave off by default (normal, 0). Use `1` when the user says high priority or important, `2` when they say urgent or emergency (it repeats until acknowledged, every 60s for 30 min), `-1` for quiet/low.
- **URL** (`-u`, with an optional `-l` label): attach one when there's an obvious link the user would tap, such as the MR/PR, pipeline or deployed page.
- **Sound** (`-s`): only if the user names one.

The script prints `sent: ...` on success. On failure it exits non-zero with the reason:

- Exit 3, credentials missing: `PUSHOVER_TOKEN` / `PUSHOVER_USER` are exported from `~/.config/zsh/pushover.zsh` (rendered by chezmoi from 1Password and sourced by `~/.zshrc`). Tell the user and suggest `chezmoi apply` then a new shell. Don't fall back to the built-in tool silently; say Pushover failed and ask whether to use the built-in notification instead.
- Pushover rejected the message: report the errors it returned.

Never print or echo the token or user key.
