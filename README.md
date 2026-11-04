# ledger-api

Small fictional ledger / bill-splitting API (Node 22, TypeScript, Express, Vitest, ESLint). It is the target app for a
CircleCI + Slack (+ Claude Code) demo. Not a real product.

```
npm ci --ignore-scripts
npm test        # vitest
npm run lint
npm start       # http://localhost:3000
```

Endpoints: `GET /health`, `POST /bills/split`, `POST /groups`, `GET /groups/:id`, `POST /groups/:id/expenses`,
`GET /groups/:id/balances`. Money is handled as integer cents (`src/money.ts`).

## Demo tooling
- `.circleci/config.yml`: workflows `ci` (lint, test, audit, gate, notify) and `release` (staging, approval, prod; fake deploys).
  `demo/*` branches are inert. `notify-orb` defaults to false until the Slack orb is wired (Phase 3).
- `scenarios/` and `scripts/scenario.sh`: staged failures (see `scenarios/README.md`).
- `scripts/reset-demo.sh`: dry-run by default; needs `.demo/reset.conf` (see `.demo/reset.conf.example`) and `DEMO_RESET_CONFIRM`.
- `CLAUDE.md`, `.claude/settings.json`: guardrails for Claude Code.

All staged scenarios, personas and seeded history in published content must be disclosed as staged.

## Release timeline notifications (scene A6)
`notify-release` jobs (staging deployed / prod deployed) post to `$SLACK_RELEASES_CHANNEL` through the orb, including on `main`
(`skip-main: false`). Needs `SLACK_RELEASES_CHANNEL` in the `demo-slack` context (Phase 3). The env-var form of the orb
`channel` parameter is UNVERIFIED until spike S8a; if it fails, hard-code the channel ID in the job. `notify-orb` is still false by default.
