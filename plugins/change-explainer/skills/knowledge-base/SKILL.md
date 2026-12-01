---
name: knowledge-base
description: Build or update the Change Explainer knowledge base for this repository (a reviewer overview at the top of the README, and Mermaid architecture diagrams in docs/architecture/) from the code, then upload it. Use when the user asks to create, build, refresh or upload the knowledge base, architecture diagrams or project overview for Change Explainer.
---

# Build the Change Explainer knowledge base

Change Explainer compares every pull request against two things: the README (only its first 6,000 characters) and up to 10 Mermaid architecture diagrams. This skill writes both from the repository and uploads them.

Upload script: `${CLAUDE_PLUGIN_ROOT}/scripts/upload-knowledge.sh`

Work only from what is in the repository (code, config, infrastructure files, docs). Never invent components, services or numbers. If something is unclear, write "Unknown:" and what is missing. Never include secrets, keys, tokens or real credentials. If the README or diagrams already exist, update them rather than starting over, and keep existing node ids.

## 1. README overview (at the very top of README.md)

Add or replace a section `## Overview for reviewers` right after the title, under 4,000 characters, with:
- What the app does and who uses it (2-3 sentences, plain words).
- Components: each deployable or runtime part (frontend, API, workers, cron jobs, database, storage, queues), one line each: what it does, where it runs, the main folder.
- External services the app calls (payments, email, auth, AI APIs, analytics) and what for.
- Data: the main data stores and the most important tables or collections, one line each.
- Request flows: the 3-5 most important flows, one line each ("Checkout: browser → POST /api/checkout → Stripe → orders table → receipt email queue").
- Access and security: how users sign in, which roles or service accounts exist, what is public.
- Deployment: where it is hosted, how it deploys (CI, commands), environments.
- Sensitive areas: code where a change is risky (auth, payments, migrations, infrastructure, permissions), with their folders.

Keep the rest of the README below this section unchanged.

## 2. Architecture diagrams (docs/architecture/*.mmd)

Write one file per view that applies to this project; skip views that do not apply:
- `system.mmd` "System": every component and external service and how they connect. Always create this one.
- `network.mmd` "Network": networks/VPCs, subnets, firewalls/security groups, load balancers, what is public or private. Only if the repo defines infrastructure.
- `access.mmd` "Access (IAM)": roles, service accounts and principals, and what each may do on which resource. Only if the repo defines permissions (IAM policies, roles, bucket or key policies).
- `dataflow.mmd` "Data flow": how the main data moves (user input → API → queue → worker → database → exports). Only if it adds something the System view does not show.
- `deployment.mmd` "Deployment": CI/CD pipeline, build, environments, where each part is deployed. Only if the repo has CI/CD config.

Every file must follow these rules exactly. Change Explainer parses them with Mermaid and maps shapes to component types.
- First line: a comment with the diagram name, e.g. `%% System`. Second line: `flowchart LR`.
- Only flowchart syntax: nodes, edges, subgraphs. No classDef, style, click, or other diagram types.
- Node ids: short, lowercase, stable (e.g. `api`, `db`, `worker`, `stripe`). The same component uses the same id in every diagram.
- Labels in double quotes, short, named as in the code (e.g. "API (Next.js)"), with extra detail after `<br>`.
- Shape = type:
  - `id(["Label"])` user or client (browser, mobile app, CLI)
  - `id["Label"]` service, function or worker
  - `id[("Label")]` database or file storage
  - `id[/"Label"/]` queue, topic or event bus
  - `id{{"Label"}}` external third-party service
  - `id[["Label"]]` config, secret or scheduled job
- Subgraphs are where things run: `subgraph cloudflare["Cloudflare"] … end`. Put each third-party service in its own provider subgraph (e.g. "Stripe"), never in the hosting platform's subgraph.
- Every edge has a label with the protocol or purpose: `api -->|SQL| db`, `web -->|HTTPS /api/checkout| api`.
- In `access.mmd`, edges go from the role or principal to the resource, labelled with the exact actions as written in the policy, e.g. `worker_role -->|sqs:ReceiveMessage, sqs:DeleteMessage| orders_queue`. Trust (who may assume a role) is an edge into the role labelled `sts:AssumeRole`.
- Under 40 nodes per diagram. Fold minor parts (log groups, alarms) into the label of the component they serve.

## 3. Check

- Check every file parses as a Mermaid flowchart, e.g. `npx -y @mermaid-js/mermaid-cli -i docs/architecture/system.mmd -o /tmp/check.svg`, and fix errors. If that tool is unavailable, check the syntax carefully by hand and say so.
- Check every edge connects two nodes that exist, and ids are consistent across files.

## 4. Upload

1. Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/upload-knowledge.sh" --dry-run` and show the user what would be sent (README size, diagram names), the files you created or changed, and your "Unknown" list.
2. Ask whether to upload. Only upload after they agree: run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/upload-knowledge.sh"`.
3. If it says there is no token or the token was rejected, run the `/change-explainer:connect` skill first, then upload again.
4. On success, give the user the review link it prints. The README is saved straight away. The diagrams arrive as **drafts** on the Knowledge page: they must open it, check each diagram, and click Save. Only saved diagrams are used to review pull requests.

The README and diagram files are normal repository files. Suggest committing them, so the next update starts from them.
