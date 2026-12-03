#!/usr/bin/env bash
# Change Explainer agent hook: sends the coding agent's final message to
# https://openui-hooks.rootxploit.io.vn so it is attached to the pull request for this branch.
# - Claude Code: Stop hook (JSON on stdin)
# - Codex: notify program (JSON as the first argument)
# - Connection test: run "change-explainer-hook.sh --test [agent-name]" inside the repository
# - Change evidence: .change-explainer/evidence/ (manifest.json + screenshots) is
#   uploaded with each summary when it changed; "--evidence [agent-name]" uploads
#   it now and prints the result
# Needs git, curl and jq. As a hook it never blocks or fails the agent.
set -u
# CHANGE_EXPLAINER_URL overrides the server (for testing against a local copy).
BASE="${CHANGE_EXPLAINER_URL:-https://openui-hooks.rootxploit.io.vn}"
URL="$BASE/api/agent/summary"
# Dashboard links printed for the user. With CHANGE_EXPLAINER_URL set (a local
# copy), the dashboard is on the same origin.
DASHBOARD="${CHANGE_EXPLAINER_DASHBOARD:-${CHANGE_EXPLAINER_URL:-https://openui.rootxploit.io.vn}}"
EVIDENCE_URL="$BASE/api/agent/evidence"

# Uploads the evidence folder of repository $1 (agent $2). Prints the server's
# answer when $3 is "verbose"; otherwise silent and skipped when unchanged.
upload_evidence() {
  local dir="$1" agent="$2" mode="${3:-quiet}" ev token branch sha remote repo stamp out code
  ev="$dir/.change-explainer/evidence"
  [ -f "$ev/manifest.json" ] || { [ "$mode" = verbose ] && echo "✗ No $ev/manifest.json"; return 1; }
  token="$(git -C "$dir" config --get change-explainer.token)" || { [ "$mode" = verbose ] && echo "✗ No token. Run: git config change-explainer.token <token>"; return 1; }
  branch="$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null)" || return 1
  sha="$(git -C "$dir" rev-parse HEAD 2>/dev/null)" || return 1
  remote="$(git -C "$dir" remote get-url origin 2>/dev/null)" || return 1
  repo="$(printf '%s' "$remote" | sed -E 's#^(git@[^:]+:|ssh://git@[^/]+/|https?://([^@/]+@)?[^/]+/)##; s#\.git$##')"
  # Same files at the same commit were already sent: skip.
  stamp="$sha-$(cat "$ev/manifest.json" "$ev"/*.png "$ev"/*.jpg "$ev"/*.jpeg "$ev"/*.webp 2>/dev/null | cksum | cut -d' ' -f1)"
  if [ "$mode" != verbose ] && [ "$(cat "$ev/.uploaded" 2>/dev/null)" = "$stamp" ]; then return 0; fi
  set -- -F "repo=$repo" -F "branch=$branch" -F "head_sha=$sha" -F "agent=$agent" -F "manifest=<$ev/manifest.json"
  for f in "$ev"/*.png "$ev"/*.jpg "$ev"/*.jpeg "$ev"/*.webp; do
    [ -f "$f" ] && set -- "$@" -F "$(basename "$f")=@$f"
  done
  out="$(curl -sS --max-time 60 -w '\n%{http_code}' -X POST "$EVIDENCE_URL" -H "Authorization: Bearer $token" "$@" 2>&1)" || {
    [ "$mode" = verbose ] && echo "✗ Could not reach $EVIDENCE_URL: $out"; return 1; }
  code="$(printf '%s' "$out" | tail -n1)"
  if [ "$code" = 200 ]; then
    printf '%s' "$stamp" > "$ev/.uploaded"
    if [ "$mode" = verbose ]; then
      echo "✓ Evidence uploaded for $repo@$branch ($(printf '%s' "$out" | sed '$d'))"
      echo "Pull requests: $DASHBOARD/projects/$repo"
    fi
    return 0
  fi
  [ "$mode" = verbose ] && echo "✗ Upload failed ($code): $(printf '%s' "$out" | sed '$d')"
  return 1
}

if [ "${1:-}" = "--evidence" ]; then
  command -v jq >/dev/null 2>&1 || { echo "✗ jq is not installed"; exit 1; }
  upload_evidence "$PWD" "${2:-manual}" verbose
  exit $?
fi

if [ "${1:-}" = "--test" ]; then
  command -v jq >/dev/null 2>&1 || { echo "✗ jq is not installed"; exit 1; }
  token="$(git config --get change-explainer.token)" || { echo "✗ No token. Run: git config change-explainer.token <token>"; exit 1; }
  remote="$(git remote get-url origin 2>/dev/null)" || { echo "✗ Not a git repository with an 'origin' remote"; exit 1; }
  repo="$(printf '%s' "$remote" | sed -E 's#^(git@[^:]+:|ssh://git@[^/]+/|https?://([^@/]+@)?[^/]+/)##; s#\.git$##')"
  branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo HEAD)"
  body="$(jq -n --arg repo "$repo" --arg agent "${2:-manual-test}" --arg branch "$branch" '{repo: $repo, agent: $agent, branch: $branch, test: true}')"
  out="$(curl -sS --max-time 15 -w '\n%{http_code}' -X POST "$URL" -H "Authorization: Bearer $token" -H "Content-Type: application/json" --data-binary "$body" 2>&1)"     || { echo "✗ Could not reach $URL: $out"; exit 1; }
  code="$(printf '%s' "$out" | tail -n1)"
  case "$code" in
    200) echo "✓ Connected: $repo → $BASE (agent ${2:-manual-test})"
         echo "Agents page: $DASHBOARD/projects/$repo/agents"; exit 0 ;;
    401) echo "✗ Token rejected for $repo. Reconnect: run /change-explainer:connect in Claude Code, or create a token on the project's Agents tab and run git config change-explainer.token again."
         echo "Agents page: $DASHBOARD/projects/$repo/agents"; exit 1 ;;
    *) echo "✗ Unexpected response ($code): $(printf '%s' "$out" | sed '$d')"; exit 1 ;;
  esac
fi

command -v jq >/dev/null 2>&1 || exit 0
if [ $# -gt 0 ]; then input="$1"; agent="codex"; else input="$(cat)"; agent="claude-code"; fi

if [ "$agent" = "codex" ]; then
  [ "$(printf '%s' "$input" | jq -r '.type // empty')" = "agent-turn-complete" ] || exit 0
  summary="$(printf '%s' "$input" | jq -r '."last-assistant-message" // empty')"
  dir="$(printf '%s' "$input" | jq -r '.cwd // empty')"
else
  transcript="$(printf '%s' "$input" | jq -r '.transcript_path // empty')"
  dir="$(printf '%s' "$input" | jq -r '.cwd // empty')"
  [ -f "$transcript" ] || exit 0
  summary="$(jq -rs '[.[] | select(.type == "assistant" and (.message.content | type) == "array")
    | [.message.content[] | select(.type == "text") | .text] | select(length > 0) | join("\n")] | last // empty' "$transcript")"
fi
dir="${dir:-$PWD}"
[ -n "$summary" ] || exit 0

# Per-repository token, kept in .git/config (never committed).
token="$(git -C "$dir" config --get change-explainer.token)" || exit 0
branch="$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null)" || exit 0
[ "$branch" != "HEAD" ] || exit 0
sha="$(git -C "$dir" rev-parse HEAD 2>/dev/null)"
remote="$(git -C "$dir" remote get-url origin 2>/dev/null)" || exit 0
repo="$(printf '%s' "$remote" | sed -E 's#^(git@[^:]+:|ssh://git@[^/]+/|https?://([^@/]+@)?[^/]+/)##; s#\.git$##')"

body="$(jq -n --arg repo "$repo" --arg branch "$branch" --arg sha "$sha" --arg agent "$agent" --arg summary "$summary" \
  '{repo: $repo, branch: $branch, head_sha: $sha, agent: $agent, summary: $summary}')"
( curl -fsS --max-time 15 -X POST "$URL" \
    -H "Authorization: Bearer $token" -H "Content-Type: application/json" \
    --data-binary "$body" >/dev/null 2>&1 & )
( upload_evidence "$dir" "$agent" quiet >/dev/null 2>&1 & )
exit 0
