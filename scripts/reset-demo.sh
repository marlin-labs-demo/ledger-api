#!/usr/bin/env bash
# Reset the demo repo to the baseline. PLAN 7.4 ORDER:
#   (a) pause  (b) close PRs + delete claude/* and demo/take-* (not golden/*)
#   (c) reset main to the baseline tag, push demo/* only if SHA differs (--force-with-lease)
#   (d) settle  (e) rotate/relink Slack LAST  (f) re-push golden/*  (g) verify
#
# SAFETY:
#   * DEFAULT IS --dry-run: prints what would happen and changes nothing.
#   * Refuses to run (even dry-run) unless ALL are true:
#       - .demo/reset.conf exists with DEMO_GITHUB_ORG, DEMO_REPO and a non-empty ALLOWED_REMOTES
#       - `origin` URL exactly equals one entry of ALLOWED_REMOTES and contains org/repo
#       - env DEMO_RESET_CONFIRM equals "<DEMO_GITHUB_ORG>/<DEMO_REPO>"
#   * --execute additionally requires all hook commands to be configured; it pushes with
#     --force-with-lease and deletes remote branches. Never run it against anything but the demo repo.
#   * Step (b) closing PRs needs the GitHub API: it is delegated to PAUSE_CMD / a hook and is NOT done with gh here.
# Usage: DEMO_RESET_CONFIRM=<org>/<repo> scripts/reset-demo.sh [--dry-run|--execute]
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
mode="dry-run"
case "${1:-}" in
  ""|--dry-run) mode="dry-run" ;;
  --execute) mode="execute" ;;
  *) echo "usage: $0 [--dry-run|--execute]" >&2; exit 2 ;;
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

# (b) delete claude/* and demo/take-* on the remote (never golden/*). PR closing is done by PAUSE_CMD/hook.
echo "(b) delete remote claude/* and demo/take-* branches"
while IFS= read -r ref; do
  [ -n "$ref" ] || continue
  run "git push origin --delete ${ref}" git push origin --delete "$ref"
done < <(git ls-remote --heads origin 'claude/*' 'demo/take-*' | awk '{sub("refs/heads/","",$2); print $2}')

# (c) reset main to the baseline tag; push demo/* only if their SHA differs
echo "(c) reset ${MAIN_BRANCH} to ${BASELINE_TAG}"
base_sha="$(git rev-parse "${BASELINE_TAG}^{commit}")"
run "git push --force-with-lease origin ${base_sha}:refs/heads/${MAIN_BRANCH}" \
  git push --force-with-lease "origin" "${base_sha}:refs/heads/${MAIN_BRANCH}"
for b in $(git for-each-ref --format='%(refname:short)' 'refs/heads/demo/*' | grep -v '^demo/take-' || true); do
  local_sha="$(git rev-parse "$b")"
  remote_sha="$(git ls-remote --heads origin "$b" | awk '{print $1}')"
  if [ "$local_sha" = "$remote_sha" ]; then echo "    $b unchanged, skip (inert, no pipeline)"; continue; fi
  lease="--force-with-lease=${b}:${remote_sha}"
  run "git push ${lease} origin ${b}" git push "$lease" origin "$b"
done

# (d) settle
hook "(d) settle: wait for main pipeline green (timeout ${SETTLE_TIMEOUT_SECS}s)" "$SETTLE_CMD"

# (e) rotate/relink Slack channels LAST so reset noise lands in the retired channel
hook "(e) rotate and relink Slack channels" "$ROTATE_CMD"

# (f) re-push golden/*
echo "(f) re-push golden/*"
for b in $(git for-each-ref --format='%(refname:short)' 'refs/heads/golden/*'); do
  run "git push --force-with-lease origin ${b}" git push --force-with-lease origin "$b"
done

# (g) verify
hook "(g) verify (50-verify.sh)" "$VERIFY_CMD"

echo "reset-demo: done (mode=$mode)"
