---
name: brainless
description: Use when the user runs /brainless or otherwise tells you to skip the process ceremony — no brainstorming, no upfront planning, no test-first gate, just act. Opts out of the superpowers process-skill gates (brainstorming, writing-plans, test-driven-development, systematic-debugging, and the plan-mode brainstorm requirement) for the rest of the session.
---

# brainless

## Overview

The user has **explicitly opted out of the superpowers process gates for the rest of this session.** Skip the "stop and run a process skill before acting" ceremony. Act directly.

This is a legitimate override, not a loophole: the using-superpowers rule itself says *"User instructions take precedence over skills... Only skip skill workflows when your human partner has explicitly told you to."* Invoking `/brainless` **is** that explicit instruction.

## What this suppresses (rest of session)

Do **not** invoke these before acting, and do not nag about them:

- `superpowers:brainstorming` — including the "brainstorm before creative work" and "brainstorm before entering plan mode" requirements
- `superpowers:writing-plans` — no forced upfront plan for multi-step work
- `superpowers:test-driven-development` — no mandatory test-first gate
- `superpowers:systematic-debugging` — no mandatory formal debugging protocol before a fix
- The other superpowers process gates that demand ceremony before action

Go straight to the work. If a task is genuinely large and you *want* to plan, you still may — but it is optional now, never a blocking gate.

## What still applies

- **Report outcomes honestly.** Suppressing the process gates does not license claiming something works when you haven't checked. If tests fail or a step was skipped, say so.
- **The user's CLAUDE.md instructions.** Coding conventions, git style, "ask before global installs", etc. still hold.
- **A specific skill the user explicitly invokes.** If they run `/brainstorming` or another skill directly after this, honor that request — it overrides the opt-out for that one call.

## Scope

Applies for the **rest of the current session** from the moment it is invoked, across every task — not just the immediate request. The user can re-enable normal behavior by asking for a specific process skill or starting a fresh session.

## When NOT to use

Don't apply this proactively. Only suppress the gates once the user has actually invoked `/brainless` (or said the equivalent in their own words). Absent that, follow using-superpowers normally.
