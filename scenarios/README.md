# Failure scenarios

Staged, deterministic failures for the demo. Apply with `scripts/scenario.sh <name> on` (reverts with `off`).
All patches apply to the `demo-baseline` tag. These are CUSTOM repo code (PLAN 7.5), disclosed as staged.

| Scenario | Mechanism | Expected result |
|---|---|---|
| `test-fail` | `splitBill` off-by-one in the remainder loop (`i <= remainder`) | `npm test` red (shares no longer sum to the total) |
| `lint-fail` | unused variable and `any` in `src/routes.ts` | `npm run lint` red |
| `vuln-dep` | adds `lodash@4.17.20` (known high-severity advisories; no install scripts) | `npm audit --audit-level=high` red. Needs registry access |
| `flaky` | `test/flaky.test.ts` fails once, then passes: a `.flaky/marker` file is created on the first run. CI carries `.flaky` via `save_cache`/`restore_cache` keyed on `pipeline.id` (not the SHA, so every new pipeline, including a retake of the same commit, starts red) | first run red, "Rerun workflow from failed" in the same pipeline green. **Staged / CUSTOM, not a real flaky test.** That a rerun keeps the same `pipeline.id` is UNVERIFIED until run on CircleCI |

Pipeline-parameter scenarios (no patch): `slow` (long `test` job), `deploy-fail` (`deploy-prod` exits 1), set via the
`scenario` pipeline parameter. `deploy-fail` and `needs-approval` (`approve-prod`) exist only in the `release` workflow, which
runs only when a pipeline is triggered on main from the CircleCI web app with `run-release=true` (a push never opens a hold).

Notes
- `test-fail` is deterministic: a rerun fails again. Only `flaky` is for the rerun scene.
- `vuln-dep` changes `package.json` and `package-lock.json`; run `npm ci --ignore-scripts` afterwards.
- Locally, `flaky` goes red then green on consecutive `npm test` runs; `scripts/scenario.sh flaky on` (and `off`) deletes
  `.flaky/`, which re-arms it.
- Never edit these files from Claude Code (denied in `.claude/settings.json`).
