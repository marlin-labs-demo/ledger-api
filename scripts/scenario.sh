#!/usr/bin/env bash
# Turn a code-level failure scenario on or off by applying/reverting scenarios/<name>.patch.
# Usage: scripts/scenario.sh <test-fail|lint-fail|vuln-dep|flaky> <on|off>
#        scripts/scenario.sh status
# Parameter scenarios (slow, deploy-fail) are CircleCI pipeline parameters, not patches.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
state=".demo/active-scenarios"
valid="test-fail lint-fail vuln-dep flaky"

usage() { echo "usage: $0 <${valid// /|}> <on|off> | status" >&2; exit 2; }

if [ "${1:-}" = "status" ]; then
  if [ -s "$state" ]; then cat "$state"; else echo "(none)"; fi
  exit 0
fi
[ $# -eq 2 ] || usage
name="$1"; mode="$2"
case " $valid " in *" $name "*) ;; *) usage ;; esac
patch="scenarios/${name}.patch"
[ -f "$patch" ] || { echo "missing $patch" >&2; exit 1; }

case "$mode" in
  on)
    git apply --check "$patch" || { echo "cannot apply $patch (already on, or tree diverged)" >&2; exit 1; }
    git apply "$patch"
    # Re-arm the staged flaky-once test locally: its first run must fail again (CI uses a per-pipeline cache).
    if [ "$name" = "flaky" ]; then rm -rf .flaky; fi
    echo "$name" >> "$state"
    echo "scenario '$name' ON. Review with: git diff"
    if [ "$name" = "vuln-dep" ]; then echo "note: run 'npm ci --ignore-scripts' to refresh node_modules"; fi
    ;;
  off)
    git apply -R --check "$patch" || { echo "cannot revert $patch (not applied?)" >&2; exit 1; }
    git apply -R "$patch"
    if [ "$name" = "flaky" ]; then rm -rf .flaky; fi
    if [ -f "$state" ]; then grep -vx "$name" "$state" > "$state.tmp" || true; mv "$state.tmp" "$state"; fi
    echo "scenario '$name' OFF."
    ;;
  *) usage ;;
esac
