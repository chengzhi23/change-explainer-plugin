---
name: evidence
description: Capture change evidence for the current branch (before/after screenshots of changed pages, before/after responses of changed API routes, and test results on both sides) and upload it to Change Explainer for the pull request. Use when the user asks for evidence, screenshots, before/after comparisons or proof of a change for Change Explainer, or before finishing a branch that changes UI or behaviour in a connected repository.
---

# Capture change evidence

Change Explainer shows evidence next to each pull request: what a changed page looked like before and after, how a changed request responds on both sides, and test results on both sides. It also lists what was not covered. You capture it into `.change-explainer/evidence/`, and the plugin uploads it.

Hook script: `${CLAUDE_PLUGIN_ROOT}/scripts/change-explainer-hook.sh`

**Links go in your reply.** The user does not see command output unless they expand it. Whenever a script prints a link (a line like `Approve at: …`, `Agents page: …`, `Knowledge page: …` or `Pull requests: …`), copy it into your reply as a clickable Markdown link, in full. Never say "see the output above" or "the link it prints".

Evidence is tied to the current commit, so finish and push your changes first. Never include secrets, tokens, cookies or personal data in screenshots or response bodies.

## 1. Set up both sides

- **Before:** check out the base branch in a separate worktree: `git worktree add <temp-dir>/base origin/<base-branch>` (usually `main`). Reuse dependencies when you can (symlink `node_modules`), copy local environment files and seed data the app needs, and start it on a different port.
- **After:** the current branch, started the usual way.
- Use the same seed data on both sides, so differences come from the code.

## 2. Capture what the diff changes

Run `git diff --stat origin/<base-branch>...HEAD` and capture only what changed:

- **Frontend:** screenshot each route or state the diff changes, from both servers, with the same route and viewport. Use Playwright if the project has it, or `npx playwright` / the browser tool you have.
  - Desktop 1280x800. Add phone 390x844 and dark mode when the layout changed.
  - PNG, JPEG or WebP, at most 2 MB each, at most 24 files. JPEG quality ~78 keeps them small.
  - Omit `before` for a page that is new.
- **Backend:** send the same requests to both servers. Record the status, content type, a short body excerpt (at most 4,000 characters, auth headers and secrets stripped) and the time taken.
- **Tests:** run the same test command on both sides. Record the counts, new tests and newly failing tests.

## 3. Write the manifest

Write `.change-explainer/evidence/manifest.json`, with the images in the same folder:

```json
{
  "screens": [
    { "route": "/settings", "viewport": "desktop", "state": "after saving a new name",
      "note": "Name field now validates length", "before": "settings-before.jpg", "after": "settings-after.jpg" }
  ],
  "requests": [
    { "method": "POST", "path": "/api/profile", "kind": "changed",
      "before": { "status": 200, "content_type": "application/json", "body": "{...}", "ms": 120 },
      "after": { "status": 422, "content_type": "application/json", "body": "{\"error\":\"name too long\"}", "ms": 95 } }
  ],
  "tests": { "command": "npm test", "before": { "passed": 212 }, "after": { "passed": 218, "failed": 0 },
             "new_tests": ["profile.test.ts"], "newly_failing": [] },
  "not_covered": [ { "layer": "backend", "title": "Email delivery", "detail": "No mail server locally" } ]
}
```

- `viewport` is `desktop` or `phone`. `kind` is `new`, `changed`, `removed`, `security` or `regression`. `layer` is `frontend`, `backend`, `database` or `tests`.
- List under `not_covered` anything the diff changes that you could not capture, and why. Never skip it silently.
- Make sure `.change-explainer/` is in `.gitignore`.

## 4. Upload and clean up

1. Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/change-explainer-hook.sh" --evidence claude-code` from the repository root and report the result. If it says there is no token or the token was rejected, run `/change-explainer:connect` first.
2. Stop the base server and remove the worktree: `git worktree remove --force <temp-dir>/base`.
3. Tell the user that the evidence shows in the pull request's Evidence (Proof) tab on Change Explainer, with a clickable link. If you know the PR number (e.g. from `gh pr view --json number`), link the report itself: the `Pull requests:` link followed by `/pull/<number>`. Otherwise give the `Pull requests:` link.

The Stop hook also uploads the folder at the end of a turn when it changed, so evidence captured later in the session still arrives.
