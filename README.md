# Change Explainer plugin for Claude Code

[Change Explainer](https://openui.rootxploit.io.vn) explains pull requests written by AI coding agents to the people who merge them: what changed, in plain words or technically, the risks, the architecture it touches, and evidence that it works.

This plugin connects Claude Code to it.

- **Stop hook:** at the end of each turn, sends Claude's final message (what it changed, tested and skipped) to the pull request for the current branch. It does nothing in repositories without a Change Explainer token.
- **`/change-explainer:connect`:** links the current repository with a device login: it shows a link and a code, you approve it on the dashboard, and this machine gets its own token. No token is copied by hand.
- **`/change-explainer:knowledge-base`:** writes a reviewer overview at the top of the README and Mermaid architecture diagrams in `docs/architecture/`, from your code, then uploads them. Diagrams arrive as drafts on the dashboard's Knowledge page for you to check and save.
- **`/change-explainer:evidence`:** captures before/after screenshots, request responses and test results for the current branch, and uploads them.

You can also just ask, e.g. "connect Change Explainer" or "build the knowledge base".

## Install

In Claude Code:

```
/plugin marketplace add thanhtranngoc2211/change-explainer-plugin
/plugin install change-explainer@change-explainer
```

Then, inside a repository that is on your Change Explainer dashboard, run `/change-explainer:connect`.

Needs `git`, `curl` and `jq`. All scripts accept `CHANGE_EXPLAINER_URL` to point at another server (e.g. a local copy for testing).

## Updating

Run `/plugin marketplace update change-explainer`, or turn on auto-update for this marketplace in `/plugin` → Marketplaces.

## Privacy

- Each machine gets its own token, saved by `scripts/connect.sh` straight into the repository's `.git/config` (never committed, never printed, never in the chat). The project's Agents tab lists connected machines; revoke one there at any time.
- The hook sends only Claude's final message of each turn, the repository name, branch and commit, plus `.change-explainer/evidence/` when it exists.
- Uploads go to `https://openui-hooks.rootxploit.io.vn`.

If you installed the Change Explainer Stop hook by hand before, remove it from your Claude Code settings. Otherwise summaries are sent twice.

## Layout

```
.claude-plugin/marketplace.json
plugins/change-explainer/
  .claude-plugin/plugin.json
  hooks/hooks.json                 Stop hook
  scripts/change-explainer-hook.sh summaries, evidence upload, connection test
  scripts/connect.sh               device login: start | wait
  scripts/upload-knowledge.sh      README + diagrams upload
  skills/{connect,knowledge-base,evidence}/SKILL.md
```
