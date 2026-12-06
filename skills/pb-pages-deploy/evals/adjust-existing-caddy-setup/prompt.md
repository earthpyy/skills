---
tags: [skill-creator]
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

the deploy setup in alumni-portal is a mess (caddy, docker-compose.yml, a deploy.yml that ssh-es in with a key and git pulls). bring it in line with my usual pocketbase + pages pipeline

Input files: docker-compose.yml, docker-compose.dev.yml, Caddyfile, Dockerfile, .github/workflows/deploy.yml, package.json, web/, pb/, README.md
