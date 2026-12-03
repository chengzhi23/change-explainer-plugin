#!/usr/bin/env bash
# Connects this repository to Change Explainer with a device login, so no
# token is copied by hand:
#   connect.sh start [label]   asks for a code and prints the approval link
#   connect.sh wait [seconds]  waits for the approval (default 240 s), then
#                              saves the new token in .git/config (never
#                              printed) and tests the connection
# Needs git, curl and jq.
set -euo pipefail
BASE="${CHANGE_EXPLAINER_URL:-https://openui-hooks.rootxploit.io.vn}"
HERE="$(cd "$(dirname "$0")" && pwd)"

command -v jq >/dev/null 2>&1 || { echo "✗ jq is not installed"; exit 1; }
gitdir="$(git rev-parse --absolute-git-dir 2>/dev/null)" || { echo "✗ Not inside a git repository"; exit 1; }
remote="$(git remote get-url origin 2>/dev/null)" || { echo "✗ This repository has no 'origin' remote"; exit 1; }
repo="$(printf '%s' "$remote" | sed -E 's#^(git@[^:]+:|ssh://git@[^/]+/|https?://([^@/]+@)?[^/]+/)##; s#\.git$##')"
state="$gitdir/change-explainer-connect.json"

post() { # path, json → body, then the HTTP code on the last line
  curl -sS --max-time 20 -w '\n%{http_code}' -X POST "$BASE$1" -H "Content-Type: application/json" --data-binary "$2"
}

case "${1:-}" in
  start)
    label="${2:-${HOSTNAME:-$(uname -n 2>/dev/null || echo machine)} · claude-code}"
    out="$(post /api/agent/connect/start "$(jq -n --arg repo "$repo" --arg label "$label" '{repo: $repo, label: $label}')")" \
      || { echo "✗ Could not reach $BASE"; exit 1; }
    code="$(printf '%s' "$out" | tail -n1)"; resp="$(printf '%s' "$out" | sed '$d')"
    [ "$code" = 200 ] || { echo "✗ Could not start ($code): $resp"; exit 1; }
    ( umask 077; printf '%s' "$resp" | jq '{device_code, user_code, verification_uri, interval}' > "$state" )
    echo "Repository: $repo"
    echo "Machine:    $label"
    echo "Code:       $(jq -r .user_code <<<"$resp")"
    echo "Approve at: $(jq -r .verification_uri <<<"$resp")"
    echo "The code expires in $(( $(jq -r .expires_in <<<"$resp") / 60 )) minutes. Then run: connect.sh wait"
    ;;
  wait)
    [ -f "$state" ] || { echo "✗ No pending request. Run: connect.sh start"; exit 1; }
    limit="${2:-240}"
    device="$(jq -r .device_code "$state")"
    interval="$(jq -r '.interval // 3' "$state")"
    body="$(jq -n --arg d "$device" '{device_code: $d}')"
    end=$(( $(date +%s) + limit ))
    while :; do
      out="$(post /api/agent/connect/poll "$body" 2>/dev/null)" || out=$'\n000'
      resp="$(printf '%s' "$out" | sed '$d')"
      case "$(jq -r '.status // empty' <<<"$resp" 2>/dev/null)" in
        approved)
          # The token goes straight into .git/config; it is never echoed.
          git config change-explainer.token "$(jq -r .token <<<"$resp")"
          rm -f "$state"
          echo "✓ Approved. This machine's token is saved in .git/config (not committed)."
          bash "$HERE/change-explainer-hook.sh" --test claude-code || true
          exit 0 ;;
        denied) rm -f "$state"; echo "✗ The request was denied on the dashboard."; exit 1 ;;
        expired) rm -f "$state"; echo "✗ The code expired or was already used. Run: connect.sh start"; exit 1 ;;
      esac
      if [ "$(date +%s)" -ge "$end" ]; then
        echo "… Still waiting for approval. Run: connect.sh wait"
        echo "Approve at: $(jq -r .verification_uri "$state")"
        exit 3
      fi
      sleep "$interval"
    done
    ;;
  *)
    echo "Usage: connect.sh start [label] | connect.sh wait [seconds]"; exit 2 ;;
esac
