# ledger-api

Small fictional ledger / bill-splitting API (Node 22, TypeScript, Express, Vitest, ESLint). It is the target app for a
CircleCI + Slack (+ Claude Code) demo. Not a real product.

```
npm ci --ignore-scripts
npm test        # vitest
npm run lint
npm start       # http://localhost:3000
```

Money is handled as integer cents (`src/money.ts`). Amounts in requests and responses are decimal strings or numbers
in the bill's currency, for example `"100.00"`.

## HTTP endpoints

| Method and path | Body | Returns |
|---|---|---|
| `GET /health` | none | service status |
| `POST /bills/split` | `total`, `parties` or `weights`, optional `tipPercent` | `total` with tip and the list of `shares` |
| `POST /groups` | `name`, `members` (array) | the new group (201) |
| `GET /groups/:id` | none | the group with its expenses |
| `POST /groups/:id/expenses` | `description`, `paidBy`, `amount`, optional `participants` | the new expense (201) |
| `GET /groups/:id/balances` | none | each member's balance |

Example: `curl -s localhost:3000/bills/split -H 'content-type: application/json' -d '{"total": "100.00", "parties": 3}'`
returns three shares that add up to the total.

## Demo tooling
- `.circleci/config.yml`: workflows `ci` (lint, test, audit, gate) and `release` (lint, test, audit, staging,
  approval, prod; fake deploys). Exactly one runs per pipeline; `demo/*` branches are inert. `notify-orb` defaults to false
  until the Slack orb is wired (Phase 3). See "Pipelines" below.
- `scenarios/` and `scripts/scenario.sh`: staged failures (see `scenarios/README.md`).
- `scripts/reset-demo.sh`: dry-run by default; `--execute` (alias `--apply`) only after Roger approves that run. Needs
  `.demo/reset.conf` (see `.demo/reset.conf.example`) and `DEMO_RESET_CONFIRM`. Branch deletions and the `main` reset go
  out as ONE atomic push with explicit leases, so a refusal (main moved, or main protected) changes nothing. It never
  edits branch protection (D6, repo visibility, is still OPEN).
- Commit identity: local git config `user.name "Demo Bot"`, `user.email demo-bot@example.invalid` (set in `.git/config`,
  not committed; re-set it after any fresh clone: `git config user.name "Demo Bot"; git config user.email demo-bot@example.invalid`).
- `CLAUDE.md`, `.claude/settings.json`: guardrails for Claude Code.

All staged scenarios, personas and seeded history in published content must be disclosed as staged.

## Pipelines
| How the pipeline starts | Workflow that runs | Hold? |
|---|---|---|
| Push to any branch except `demo/*` (including `main`) | `ci`: lint, test, audit, ci-gate | no |
| CircleCI web app, project, branch `main`, **Trigger Pipeline**, Add Parameters: boolean `run-release` = `true` (optionally string `scenario` = `slow` / `deploy-fail`) | `release`: lint, test, audit, deploy-staging, approve-prod, deploy-prod (needs approve-prod AND lint, test, audit) | yes, `approve-prod` |
| Push to `demo/*` | none (inert) | no |

`run-release` defaults to false, so a push never runs tests twice, never posts a staging message and never leaves an
approval hold open. The web-app trigger was chosen over a tag trigger: no tag filters and no tags to clean up on reset.
That the Trigger Pipeline dialog offers parameters for a GitHub App project is UNVERIFIED until the first live release run.

## Slack orb contract (`demo-slack` context)
The `demo-slack` context must exist even while `notify-orb=false` (the `notify-release` jobs attach it). For `notify-orb=true` it
must hold all three variables; values are channel IDs (for example `C0123456789`), not `#names`:

| Context variable | Meaning |
|---|---|
| `SLACK_ACCESS_TOKEN` | Bot token. This is the only name the circleci/slack orb reads. If a script uploads it from the Keychain item `SLACK_ORB_BOT_TOKEN`, it lands in the context as `SLACK_ACCESS_TOKEN`. |
| `SLACK_DEFAULT_CHANNEL` | ID of `#builds` for recording (`#builds-rehearsal` during spikes and rehearsals) |
| `SLACK_RELEASES_CHANNEL` | ID of `#releases` |

With `notify-orb=true`, every `notify-release` job first runs a guard step that FAILS the job (red) if any of the three is missing
or empty, or a channel looks like `#name`. It prints variable names only, never values. Without the guard the orb goes
green and posts nothing when a channel is unset (F7, review 2026-11-04).

## Release timeline notifications (scene A6)
D8 (2026-11-30): these are the ONLY orb posts. `ci` has no notify jobs; CI alerts come from the native CircleCI Slack app.

`notify-release` jobs (staging deployed / prod deployed) post to `$SLACK_RELEASES_CHANNEL` through the orb, so a full release run with `notify-orb=true` gives TWO orb posts in #releases (staging deployed, prod
deployed). They run only in a `release` pipeline (see "Pipelines"). The env-var form of the orb
`channel` parameter is UNVERIFIED until spike S8a; if it fails, hard-code the channel ID in the job. `notify-orb` is still false by default.
