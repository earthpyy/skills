#!/usr/bin/env bash
# Waits until the CI for one PR/MR head commit reaches a final state, then prints one RESULT line.
#
#   bash wait-pipeline.sh github <pr-number> <head-sha>
#   bash wait-pipeline.sh gitlab <host> <url-encoded-project> <mr-iid> <head-sha>
#
# RESULT=success | failed | canceled | skipped | manual | none | merged | closed | timeout | error
#   none    = no pipeline/checks appeared for <head-sha> within 10 minutes
#   merged/closed = the PR/MR stopped being open while we waited
# Run it from inside the repo (GitHub mode uses the gh CLI against the current repo).
set -u

POLL=60          # seconds between checks
NONE_AFTER=600   # give up waiting for a pipeline to appear after this long
MAX=14400        # hard stop after 4h

forge=${1:-}
start=$(date +%s)
elapsed() { echo $(( $(date +%s) - start )); }
finish() { echo "RESULT=$1${2:+ $2}"; exit 0; }

case "$forge" in
github)
  pr=$2 sha=$3
  while :; do
    view=$(gh pr view "$pr" --json state,headRefOid 2>&1) || finish error "gh pr view: $view"
    state=$(jq -r .state <<<"$view")
    [ "$state" = MERGED ] && finish merged
    [ "$state" = CLOSED ] && finish closed
    if [ "$(jq -r .headRefOid <<<"$view")" = "$sha" ]; then
      buckets=$(gh pr checks "$pr" --json bucket -q '[.[].bucket] | join(" ")' 2>/dev/null || true)
      if [ -n "$buckets" ]; then
        case " $buckets " in
          *" pending "*) ;;                        # still running
          *" fail "*)    finish failed ;;
          *" cancel "*)  finish canceled ;;
          *)             finish success ;;
        esac
      elif [ "$(elapsed)" -ge "$NONE_AFTER" ]; then
        finish none
      fi
    fi
    [ "$(elapsed)" -ge "$MAX" ] && finish timeout
    sleep "$POLL"
  done
  ;;
gitlab)
  host=$2 project=$3 iid=$4 sha=$5
  TOKEN=$(jq -r '.env.GITLAB_PERSONAL_ACCESS_TOKEN' "$CLAUDE_CONFIG_DIR/settings.json")
  url="https://$host/api/v4/projects/$project/merge_requests/$iid"
  while :; do
    mr=$(curl -sS --fail --header "PRIVATE-TOKEN: $TOKEN" "$url" 2>&1) || finish error "GitLab API: $mr"
    state=$(jq -r .state <<<"$mr")
    [ "$state" = merged ] && finish merged
    [ "$state" = closed ] && finish closed
    psha=$(jq -r '.head_pipeline.sha // empty' <<<"$mr")
    pstatus=$(jq -r '.head_pipeline.status // empty' <<<"$mr")
    if [ "$psha" = "$sha" ]; then
      case "$pstatus" in
        success|failed|canceled|skipped|manual) finish "$pstatus" ;;
      esac
    elif [ "$(elapsed)" -ge "$NONE_AFTER" ]; then
      finish none
    fi
    [ "$(elapsed)" -ge "$MAX" ] && finish timeout
    sleep "$POLL"
  done
  ;;
*)
  finish error "usage: wait-pipeline.sh github <pr> <sha> | gitlab <host> <project> <iid> <sha>"
  ;;
esac
