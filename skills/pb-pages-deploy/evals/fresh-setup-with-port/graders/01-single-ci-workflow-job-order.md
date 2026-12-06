---
type: llm
focus: trace
weight: 1
---

.github/workflows/ci.yml is the only workflow and has jobs checks, build-image, deploy-backend and deploy-frontend, with deploy-frontend depending on deploy-backend
