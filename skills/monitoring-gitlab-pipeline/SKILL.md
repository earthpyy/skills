---
name: monitoring-gitlab-pipeline
description: Watches the latest GitLab CI pipeline on the current branch in the background and sends a push notification when it finishes (success, failed, canceled, skipped or manual). Use when the user runs /monitoring-gitlab-pipeline or asks things like "watch the pipeline", "tell me when CI is done", "monitor the build on this branch", "ping me when the pipeline passes or fails", or "keep an eye on gitlab ci" after pushing to a GitLab repo. Not for GitHub Actions, and not for debugging a failed job's log (read the job log instead).
allowed-tools: [Bash, Read, ToolSearch, PushNotification]
---

# Monitor GitLab Pipeline

The user wants to get on with other work and hear back when CI finishes. Find the pipeline, start a background poller, and hand control straight back to the user. When the poller exits, the harness wakes you, and you send the notification.

## 1. Find the pipeline

- Branch: `git branch --show-current`. If it's empty (detached HEAD or not a repo), say so and stop.
- From `git remote get-url origin`, get the `HOST` (for example `gitlab.c0d1um.io`) and the `PROJECT_PATH` (`group/project`, without `.git`). Both the SSH form `git@host:path.git` and the HTTPS form `https://host/path.git` are common. The API accepts the URL-encoded path as the project ID (`group%2Fproject`), so you don't need to look up a numeric ID.
- Load the token without printing it, then get the newest pipeline for the branch:

  ```bash
  TOKEN=$(jq -r '.env.GITLAB_PERSONAL_ACCESS_TOKEN' "$CLAUDE_CONFIG_DIR/settings.json")
  curl -sS --header "PRIVATE-TOKEN: $TOKEN" \
    "https://$HOST/api/v4/projects/$PROJECT/pipelines?ref=$BRANCH&order_by=id&sort=desc&per_page=1" \
    | jq '.[0] | {id, status, web_url}'
  ```

- If the result is `null`, there's no pipeline on this branch yet. Say `No pipeline found on <branch>` and stop. A push may still be registering, so suggest trying again in a moment.
- If the status is already terminal (`success`, `failed`, `canceled`, `skipped`, `manual`), skip to step 3, since there's nothing to wait for.

## 2. Start the poller

Run this with `run_in_background: true`, with the values filled in, so the process is self-contained:

```bash
TOKEN=$(jq -r '.env.GITLAB_PERSONAL_ACCESS_TOKEN' "$CLAUDE_CONFIG_DIR/settings.json")
URL="https://<host>/api/v4/projects/<url-encoded-project>/pipelines/<pipeline_id>"
until
  STATUS=$(curl -sS --header "PRIVATE-TOKEN: $TOKEN" "$URL" | jq -r '.status')
  [[ "$STATUS" =~ ^(success|failed|canceled|skipped|manual)$ ]]
do sleep 60; done
echo "TERMINAL=$STATUS"
```

The loop checks before it sleeps, so a pipeline that finishes quickly is caught at once, and it polls once a minute. That interval is gentle on the API and fast enough for a notification.

Then tell the user in one line and stop: `Monitoring <project> pipeline #<id> on <branch>. I'll notify you when it finishes: <web_url>`

## 3. When it finishes

When the background command exits, read its output and find the `TERMINAL=<status>` line.

- If it's there, send a `PushNotification` (load it with ToolSearch if needed) with the title `Pipeline <status>: <branch>` and the body `<project> #<id> <web_url>`, then print a one-line result.
- If it's missing (curl kept failing, the token expired, or the process crashed), tell the user the monitor died and why, if the output shows it. Don't send a success or failure notification you can't back up.

## Notes

- The poller follows the pipeline that was newest when it started. A later push starts a new pipeline that this poller doesn't follow, so run the skill again for that one.
- Several monitors can run at once, for example one per branch. They don't share any state.
- Never echo the token into chat or into the background command's output.
