---
tags: [skill-creator]
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

set up the CI/CD for club-booking the same way as my other pocketbase projects: github actions, image to ghcr, deploy the pb container to the VPS over tailscale ssh, frontend on cloudflare pages. put pocketbase on port 8093, domain is club.example.org

Input files: package.json, web/, pb/, README.md, .gitignore
