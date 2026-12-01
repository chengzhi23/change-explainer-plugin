#!/usr/bin/env bash
# Uploads this repository's README and architecture diagrams to Change Explainer.
#   upload-knowledge.sh [--readme FILE] [--diagrams DIR] [--no-readme] [--dry-run]
# Defaults: README.md and docs/architecture/*.mmd. Each diagram's name is its
# first line "%% Name", or the file name ("data-flow.mmd" → "Data flow").
# Both apply straight away: the README becomes the project's README, and each
# diagram replaces the one with the same name (or is added). A diagram the
# server can't read becomes a draft on the Knowledge page. Needs git, curl and
# jq, and the token from /change-explainer:connect (git config change-explainer.token).
set -euo pipefail
URL="${CHANGE_EXPLAINER_URL:-https://openui-hooks.rootxploit.io.vn}/api/agent/knowledge"

readme="README.md"
diagrams="docs/architecture"
dry=""
while [ $# -gt 0 ]; do
  case "$1" in
    --readme) readme="$2"; shift 2 ;;
    --no-readme) readme=""; shift ;;
    --diagrams) diagrams="$2"; shift 2 ;;
    --dry-run) dry=1; shift ;;
    *) echo "✗ Unknown option: $1"; exit 2 ;;
  esac
done

command -v jq >/dev/null 2>&1 || { echo "✗ jq is not installed"; exit 1; }
token="$(git config --get change-explainer.token)" || { echo "✗ No token. Run /change-explainer:connect first."; exit 1; }
remote="$(git remote get-url origin 2>/dev/null)" || { echo "✗ Not a git repository with an 'origin' remote"; exit 1; }
repo="$(printf '%s' "$remote" | sed -E 's#^(git@[^:]+:|ssh://git@[^/]+/|https?://([^@/]+@)?[^/]+/)##; s#\.git$##')"

# Diagrams as a JSON array of {name, mermaid}.
list='[]'
if [ -d "$diagrams" ]; then
  for f in "$diagrams"/*.mmd "$diagrams"/*.mermaid; do
    [ -f "$f" ] || continue
    name="$(head -n1 "$f" | sed -nE 's/^[[:space:]]*%%[[:space:]]*(.+[^[:space:]])[[:space:]]*$/\1/p')"
    if [ -z "$name" ]; then
      base="$(basename "$f")"; base="${base%.*}"; base="${base//[-_]/ }"
      name="$(printf '%s' "${base:0:1}" | tr '[:lower:]' '[:upper:]')${base:1}"
    fi
    list="$(jq --arg name "$name" --rawfile mermaid "$f" '. + [{name: $name, mermaid: $mermaid}]' <<<"$list")"
  done
fi

if [ -n "$readme" ] && [ -f "$readme" ]; then
  body="$(jq -n --arg repo "$repo" --arg name "$(basename "$readme")" --rawfile text "$readme" --argjson d "$list" \
    '{repo: $repo, agent: "claude-code", readme: {name: $name, text: $text}} + (if ($d | length) > 0 then {diagrams: $d} else {} end)')"
else
  [ -n "$readme" ] && echo "• No $readme: sending diagrams only"
  body="$(jq -n --arg repo "$repo" --argjson d "$list" '{repo: $repo, agent: "claude-code", diagrams: $d}')"
fi

echo "Repository: $repo"
echo "README: $(jq -r 'if .readme then "\(.readme.name) (\(.readme.text | length) chars)" else "not sent" end' <<<"$body")"
echo "Diagrams: $(jq -r '[.diagrams[]?.name] | if length > 0 then join(", ") else "none" end' <<<"$body")"
[ "$(jq '(.readme != null) or ((.diagrams // []) | length > 0)' <<<"$body")" = true ] || { echo "✗ Nothing to upload"; exit 1; }
[ -z "$dry" ] || { echo "(dry run: nothing sent)"; exit 0; }

out="$(curl -sS --max-time 30 -w '\n%{http_code}' -X POST "$URL" -H "Authorization: Bearer $token" \
  -H "Content-Type: application/json" --data-binary "$body" 2>&1)" || { echo "✗ Could not reach $URL: $out"; exit 1; }
code="$(printf '%s' "$out" | tail -n1)"
resp="$(printf '%s' "$out" | sed '$d')"
case "$code" in
  200)
    echo "✓ Uploaded$(jq -r 'if .readme then " (README saved)" else "" end' <<<"$resp")."
    jq -r '.diagrams[]? | "  \(.name): \(if .result == "draft" then "NOT applied: \(.error) (fix it on the Knowledge page)" else .result end)"' <<<"$resp"
    echo "Knowledge page: $(jq -r '.review' <<<"$resp")"
    [ "$(jq '[.diagrams[]? | select(.result == "draft")] | length' <<<"$resp")" = 0 ] || exit 4 ;;
  401) echo "✗ Token rejected for $repo. Run /change-explainer:connect again."; exit 1 ;;
  *) echo "✗ Upload failed ($code): $resp"; exit 1 ;;
esac
