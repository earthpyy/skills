---
name: brainless
description: Turns off the superpowers process gates (brainstorming, writing-plans, test-driven-development, systematic-debugging, and the brainstorm-before-plan-mode rule) for the rest of the session so Claude acts directly. Use when the user runs /brainless or says the same thing in their own words, such as "skip the ceremony", "no brainstorming, just do it", "don't plan, just act", or "stop asking me to brainstorm". Don't use it on your own initiative. Only the user can opt out of the gates.
---

# brainless

The user has opted out of the superpowers process gates for the rest of this session. Stop running a process skill before acting, and do the work.

This is the user's own override, not a loophole. using-superpowers says that user instructions take precedence over skills and that its workflows may be skipped when the user explicitly says so. `/brainless` is that explicit instruction.

## What to stop doing

For every task from now until the session ends, don't invoke these as a gate before acting, and don't suggest them:

- `superpowers:brainstorming`, including "brainstorm before creative work" and "brainstorm before entering plan mode"
- `superpowers:writing-plans`: no forced upfront plan for multi-step work
- `superpowers:test-driven-development`: no test-first requirement
- `superpowers:systematic-debugging`: no formal debugging protocol before a fix
- any other superpowers skill whose job is to make you stop and follow a process before acting

The user chose speed over ceremony, so reaching for these anyway, or asking "should I brainstorm first?", undoes the choice they just made. You can still plan or write a test first when you judge it actually helps the task. That is your own call now, not a gate.

## What still holds

- **Honest reporting.** Dropping the process doesn't drop verification. If you didn't run the tests, or something failed or was skipped, say so plainly.
- **The user's CLAUDE.md.** Coding conventions, git style, asking before global installs, stopping the services you started, and so on all still apply. Those are the user's standing preferences, not process gates.
- **Skills the user calls explicitly.** If they later run `/brainstorming` or ask for a plan, do it. A direct request beats the opt-out for that one call.
- **Non-process skills.** Domain and tool skills (docx, pdf, rex and similar) still trigger normally. They help you do the work rather than delay it.

## Scope

The opt-out lasts from the moment it's invoked until the session ends, across every task, not just the current request. It ends when the user asks for a process skill again or starts a new session.
