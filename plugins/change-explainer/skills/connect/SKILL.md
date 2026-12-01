---
name: connect
description: Connect the current git repository to Change Explainer, the dashboard that explains AI-written pull requests, and test the connection. Use when the user asks to connect, set up, link or test Change Explainer, or when another change-explainer skill reports a missing or rejected token.
---

# Connect this repository to Change Explainer

The plugin's Stop hook sends your final message to Change Explainer at the end of each turn, so it is attached to this branch's pull request. It only does this in repositories that have a Change Explainer token in `.git/config`. This skill sets that token up.

Hook script: `${CLAUDE_PLUGIN_ROOT}/scripts/change-explainer-hook.sh`

## Steps

1. **Check the repository.** Run `git remote get-url origin`. It must be a GitHub repository. Work out `owner/repo` from it. Check that `jq` and `curl` are installed (`command -v jq curl`). If `jq` is missing, tell the user how to install it for their OS and stop.

2. **Check for an existing token.** Run `git config --get change-explainer.token >/dev/null && echo set || echo missing`. Never print the token itself. If it is set, go to step 4.

3. **Get a token.** Tell the user:
   - Open `https://openui.rootxploit.io.vn/projects/<owner>/<repo>/agents` and click **Create token**. Copy it: it is shown once.
   - If the project is not on the dashboard, install the Change Explainer GitHub App on the repository first (from the dashboard's home page).
   - Then run this in the Claude Code prompt, with the token in place of `<token>`:
     `! git config change-explainer.token <token>`

   Tell them to run it with `!` themselves: never ask them to paste the token into the chat, and never write, echo or log it yourself. Wait until they say it's done.

4. **Test the connection.** Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/change-explainer-hook.sh" --test claude-code` and report the result.
   - `✓ Connected`: done. The Agents page now shows the connection as green.
   - `Token rejected`: the token is wrong or was replaced. Go back to step 3.
   - Anything else: show the message and stop.

5. **Remove a hand-installed hook.** Search `~/.claude/settings.json`, `.claude/settings.json` and `.claude/settings.local.json` for `change-explainer-hook.sh`. If a Stop hook there runs it, summaries would be sent twice. Show the user the entry and offer to remove it. Remove it only if they agree.

6. **Keep evidence out of git.** If `.gitignore` does not contain `.change-explainer/`, offer to add it.

Finish by telling the user what else they can do: `/change-explainer:knowledge-base` builds the README overview and architecture diagrams that PR reports are compared against, and `/change-explainer:evidence` captures before/after screenshots and test results for the current branch.
