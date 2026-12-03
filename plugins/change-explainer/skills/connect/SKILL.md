---
name: connect
description: Connect the current git repository to Change Explainer, the dashboard that explains AI-written pull requests, and test the connection. Use when the user asks to connect, set up, link or test Change Explainer, or when another change-explainer skill reports a missing or rejected token.
---

# Connect this repository to Change Explainer

The plugin's Stop hook sends your final message to Change Explainer at the end of each turn, so it is attached to this branch's pull request. It only does this in repositories that have a Change Explainer token in `.git/config`. This skill sets that token up.

Hook script: `${CLAUDE_PLUGIN_ROOT}/scripts/change-explainer-hook.sh`

**Links go in your reply.** The user does not see command output unless they expand it. Whenever a script prints a link (a line like `Approve at: …`, `Agents page: …`, `Knowledge page: …` or `Pull requests: …`), copy it into your reply as a clickable Markdown link, in full. Never say "see the output above" or "the link it prints".

## Steps

1. **Check the repository.** Run `git remote get-url origin`. It must be a GitHub repository. Work out `owner/repo` from it. Check that `jq` and `curl` are installed (`command -v jq curl`). If `jq` is missing, tell the user how to install it for their OS and stop.

2. **Check for an existing token.** Run `git config --get change-explainer.token >/dev/null && echo set || echo missing`. Never print the token itself. If it is set, go to step 4; if that test fails with "Token rejected", come back to step 3.

3. **Connect with a device login.** No token is copied by hand.
   1. Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/connect.sh" start`. It prints a code like `BCDF-2345` and an approval link.
   2. In your reply, write the code and the full `Approve at:` link as a clickable Markdown link, and tell them: open it, check the code matches, and click **Approve**. They must be signed in to the dashboard. If the page says the repository is not on Change Explainer, they need to install the Change Explainer GitHub App on it first (from the dashboard's projects page).
   3. Right away, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/connect.sh" wait` with a Bash timeout of 300000 ms. It waits up to 4 minutes, saves this machine's own token into `.git/config` without printing it, and tests the connection.
      - `✓ Approved` and `✓ Connected`: done. Give the user the `Agents page:` link.
      - `… Still waiting`: give the user the `Approve at:` link again, ask whether they approved it, then run `wait` again.
      - `denied` or `expired`: start again from step 1 if the user wants.

   **Manual fallback** (only if the device login can't work, e.g. the user can't reach the dashboard from a browser): they create a token on `https://openui.rootxploit.io.vn/projects/<owner>/<repo>/agents` (Manual token) and run `! git config change-explainer.token <token>` in the Claude Code prompt themselves. Never ask them to paste a token into the chat, and never write, echo or log one yourself.

4. **Test the connection** (if step 3 did not already): run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/change-explainer-hook.sh" --test claude-code` and report the result.
   - `✓ Connected`: done. Give the user the `Agents page:` link: it shows the connection as green and lists this machine.
   - `Token rejected`: the token was revoked or replaced. Go back to step 3.
   - Anything else: show the message and stop.

5. **Remove a hand-installed hook.** Search `~/.claude/settings.json`, `.claude/settings.json` and `.claude/settings.local.json` for `change-explainer-hook.sh`. If a Stop hook there runs it, summaries would be sent twice. Show the user the entry and offer to remove it. Remove it only if they agree.

6. **Keep evidence out of git.** If `.gitignore` does not contain `.change-explainer/`, offer to add it.

Finish by telling the user what else they can do: `/change-explainer:knowledge-base` builds the README overview and architecture diagrams that PR reports are compared against, and `/change-explainer:evidence` captures before/after screenshots and test results for the current branch.
