#!/usr/bin/env bash
# Send a Pushover notification.
# Usage: send.sh [-t title] [-p priority] [-u url] [-l url_title] [-s sound] message
# Needs PUSHOVER_TOKEN and PUSHOVER_USER in the environment.
set -euo pipefail

title="" priority="" url="" url_title="" sound=""
while getopts "t:p:u:l:s:" opt; do
  case $opt in
    t) title=$OPTARG ;;
    p) priority=$OPTARG ;;
    u) url=$OPTARG ;;
    l) url_title=$OPTARG ;;
    s) sound=$OPTARG ;;
    *) echo "bad option" >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
message=${1:-}

if [[ -z "$message" ]]; then
  echo "error: message is required" >&2; exit 2
fi
if [[ -z "${PUSHOVER_TOKEN:-}" || -z "${PUSHOVER_USER:-}" ]]; then
  echo "error: PUSHOVER_TOKEN and PUSHOVER_USER must be set (see ~/.config/zsh/pushover.zsh)" >&2; exit 3
fi

# Default title: the Rex session label, else the git repo name, else the directory name.
if [[ -z "$title" ]]; then
  if [[ -n "${REX_BLOCK:-}" ]] && command -v rex >/dev/null; then
    title=$(rex session inspect "$REX_BLOCK" --json 2>/dev/null | jq -r '.session.label // .label // empty' 2>/dev/null || true)
  fi
  if [[ -z "$title" ]]; then
    top=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
    title=$(basename "$top")
  fi
fi

args=(--form-string "token=$PUSHOVER_TOKEN" --form-string "user=$PUSHOVER_USER"
      --form-string "title=$title" --form-string "message=$message")
[[ -n "$priority" ]] && args+=(--form-string "priority=$priority")
# Emergency priority needs retry/expire: re-alert every 60s for up to 30 min.
[[ "$priority" == "2" ]] && args+=(--form-string "retry=60" --form-string "expire=1800")
[[ -n "$url" ]] && args+=(--form-string "url=$url")
[[ -n "$url_title" ]] && args+=(--form-string "url_title=$url_title")
[[ -n "$sound" ]] && args+=(--form-string "sound=$sound")

resp=$(curl -sS https://api.pushover.net/1/messages.json "${args[@]}")
if [[ $(jq -r '.status' <<<"$resp") == "1" ]]; then
  echo "sent: [$title] $message"
else
  echo "error: Pushover rejected the message: $(jq -c '.errors // .' <<<"$resp")" >&2
  exit 1
fi
