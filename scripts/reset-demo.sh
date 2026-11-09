#!/usr/bin/env bash
# Reset the demo repo to the baseline. PLAN 7.4 ORDER:
#   (a) pause  (b) close PRs + delete claude/* and demo/take-* (not golden/*)
#   (c) reset main to the baseline tag, push demo/* only if SHA differs
#   (d) settle  (e) rotate/relink Slack LAST  (f) re-push golden/*  (g) verify
#
# SAFETY:
#   * DEFAULT IS --dry-run: prints what would happen and changes nothing (it does read the remote's
#     branch list with `git ls-remote`).
#   * Refuses to run (even dry-run) unless ALL are true:
#       - .demo/reset.conf exists with DEMO_GITHUB_ORG, DEMO_REPO and a non-empty ALLOWED_REMOTES
#       - `origin` URL exactly equals one entry of ALLOWED_REMOTES and contains org/repo
#       - env DEMO_RESET_CONFIRM equals "<DEMO_GITHUB_ORG>/<DEMO_REPO>"
#   * --execute (alias --apply) additionally requires all hook commands to be configured. Roger approves
#     each such run; the mcp-guard hook asks for approval on any --apply/--execute run of this script.
#   * Steps (b) and (c) are ONE `git push --atomic` with an explicit --force-with-lease=<ref>:<sha> per ref,
#     taken from a fresh `git ls-remote`, so stale local tracking refs cannot cause a refusal, and if
#     GitHub refuses any ref (main moved since the read, or main is protected against force-push) NOTHING
#     is changed on the remote: no branch is deleted before main is reset (F12, review 2026-11-04).
#   * This script never changes branch protection or rulesets. If main is protected, the atomic push is
#     refused and you lift protection in the GitHub UI yourself (repo visibility and protection: D6, OPEN).
#   * Step (b) closing PRs needs the GitHub API: it is delegated to PAUSE_CMD / a hook and is NOT done with gh here.
#   * Hooks get RESET_BASE_SHA (baseline commit) and RESET_MAIN_PUSHED (1 or 0) in their environment.
#     SETTLE_CMD must wait for the `ci` workflow of the pipeline for RESET_BASE_SHA only. A push never
#     starts `release` (run-release defaults to false), so no approval hold blocks the wait. Settle is
#     skipped when main was already at the baseline (no new pipeline to wait for).
# Usage: DEMO_RESET_CONFIRM=<org>/<repo> scripts/reset-demo.sh [--dry-run|--execute|--apply]
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
mode="dry-run"
case "${1:-}" in
  ""|--dry-run) mode="dry-run" ;;
  --execute|--apply) mode="execute" ;;
  *) echo "usage: $0 [--dry-run|--execute|--apply]" >&2; exit 2 ;;
esac

die() { echo "reset-demo: REFUSING: $*" >&2; exit 1; }

conf=".demo/reset.conf"
[ -f "$conf" ] || die "$conf not found (copy .demo/reset.conf.example)"
DEMO_GITHUB_ORG=""; DEMO_REPO=""; ALLOWED_REMOTES=""; BASELINE_TAG="demo-baseline"; MAIN_BRANCH="main"
PAUSE_CMD=""; SETTLE_CMD=""; ROTATE_CMD=""; VERIFY_CMD=""; SETTLE_TIMEOUT_SECS=900
# shellcheck disable=SC1090
. "$conf"

[ -n "$DEMO_GITHUB_ORG" ] && [ -n "$DEMO_REPO" ] || die "DEMO_GITHUB_ORG and DEMO_REPO must be set in $conf"
[ -n "$ALLOWED_REMOTES" ] || die "ALLOWED_REMOTES allow-list is empty in $conf"
[ "${DEMO_RESET_CONFIRM:-}" = "${DEMO_GITHUB_ORG}/${DEMO_REPO}" ] \
  || die "set DEMO_RESET_CONFIRM=${DEMO_GITHUB_ORG}/${DEMO_REPO} to confirm the target"

origin="$(git remote get-url origin 2>/dev/null)" || die "no 'origin' remote configured"
ok=0
for allowed in $ALLOWED_REMOTES; do [ "$origin" = "$allowed" ] && ok=1; done
[ "$ok" = 1 ] || die "origin '$origin' is not in ALLOWED_REMOTES"
case "$origin" in *"${DEMO_GITHUB_ORG}/${DEMO_REPO}"*) ;; *) die "origin does not match ${DEMO_GITHUB_ORG}/${DEMO_REPO}" ;; esac
git rev-parse -q --verify "refs/tags/${BASELINE_TAG}" >/dev/null || die "tag ${BASELINE_TAG} not found"

if [ "$mode" = "execute" ]; then
  for v in PAUSE_CMD SETTLE_CMD ROTATE_CMD VERIFY_CMD; do
    [ -n "${!v}" ] || die "--execute needs $v configured in $conf"
  done
fi

run() { # run <description> <command...>
  if [ "$mode" = "dry-run" ]; then echo "[dry-run] $1"; else echo "[execute] $1"; "${@:2}"; fi
}
hook() { # hook <label> <cmd>
  if [ "$mode" = "dry-run" ]; then echo "[dry-run] ${1}: ${2:-<unset hook>}"; else echo "[execute] $1"; bash -c "$2"; fi
}

echo "reset-demo: mode=$mode target=${DEMO_GITHUB_ORG}/${DEMO_REPO} origin=$origin"

# (a) pause
hook "(a) pause: cancel running/on-hold workflows" "$PAUSE_CMD"

# Read the remote once. Every lease below is explicit (ref:sha from this read).
heads="$(git ls-remote --heads origin)" || die "cannot list branches on origin"
remote_sha() { printf '%s\n' "$heads" | awk -v r="refs/heads/$1" '$2 == r { print $1; exit }'; }
base_sha="$(git rev-parse "${BASELINE_TAG}^{commit}")"
export RESET_BASE_SHA="$base_sha"

leases=(); refspecs=()
add() { # add <branch> <new-sha-or-empty-for-delete> <description>
  leases+=("--force-with-lease=refs/heads/${1}:$(remote_sha "$1")")
  refspecs+=("${2}:refs/heads/${1}")
  echo "    $3"
}

# (b) delete claude/* and demo/take-* on the remote (never golden/*). PR closing is done by PAUSE_CMD/hook.
echo "(b) delete remote claude/* and demo/take-* branches"
while IFS= read -r ref; do
  [ -n "$ref" ] || continue
  add "$ref" "" "delete ${ref}"
done < <(printf '%s\n' "$heads" | awk '{ sub("^refs/heads/", "", $2); print $2 }' | grep -E '^(claude/|demo/take-)' || true)

# (c) reset main to the baseline tag; push demo/* only if their SHA differs
echo "(c) reset ${MAIN_BRANCH} to ${BASELINE_TAG} (${base_sha})"
main_remote="$(remote_sha "$MAIN_BRANCH")"
[ -n "$main_remote" ] || die "origin has no ${MAIN_BRANCH} branch"
export RESET_MAIN_PUSHED=0
if [ "$main_remote" = "$base_sha" ]; then
  echo "    ${MAIN_BRANCH} already at ${BASELINE_TAG}, skip"
else
  RESET_MAIN_PUSHED=1
  add "$MAIN_BRANCH" "$base_sha" "${MAIN_BRANCH} ${main_remote} -> ${base_sha}"
fi
for b in $(git for-each-ref --format='%(refname:short)' 'refs/heads/demo/*' | grep -v '^demo/take-' || true); do
  local_sha="$(git rev-parse "$b")"
  if [ "$local_sha" = "$(remote_sha "$b")" ]; then echo "    $b unchanged, skip (inert, no pipeline)"; continue; fi
  add "$b" "$local_sha" "push ${b} (${local_sha})"
done

if [ "${#refspecs[@]}" -eq 0 ]; then
  echo "    nothing to push for (b) and (c)"
else
  run "git push --atomic ${leases[*]} origin ${refspecs[*]}" \
    git push --atomic "${leases[@]}" origin "${refspecs[@]}" \
    || die "atomic push refused; NOTHING was changed on origin (main moved or is protected?). Pause (a) already ran."
fi

# (d) settle
if [ "$RESET_MAIN_PUSHED" = 1 ]; then
  hook "(d) settle: wait for the ci workflow on ${base_sha} to finish green (timeout ${SETTLE_TIMEOUT_SECS}s)" "$SETTLE_CMD"
else
  echo "(d) settle: skipped, ${MAIN_BRANCH} was already at ${BASELINE_TAG} (no new pipeline)"
fi

# (e) rotate/relink Slack channels LAST so reset noise lands in the retired channel
hook "(e) rotate and relink Slack channels" "$ROTATE_CMD"

# (f) re-push golden/* (explicit lease; skip if unchanged)
echo "(f) re-push golden/*"
for b in $(git for-each-ref --format='%(refname:short)' 'refs/heads/golden/*'); do
  local_sha="$(git rev-parse "$b")"
  r_sha="$(remote_sha "$b")"
  if [ "$local_sha" = "$r_sha" ]; then echo "    $b unchanged, skip"; continue; fi
  lease="--force-with-lease=refs/heads/${b}:${r_sha}"
  run "git push ${lease} origin ${b}" git push "$lease" origin "${local_sha}:refs/heads/${b}"
done

# (g) verify
hook "(g) verify (50-verify.sh)" "$VERIFY_CMD"

echo "reset-demo: done (mode=$mode)"
