#!/usr/bin/env bash
# Fake deploy used by the demo pipeline. Deploys nothing; no network, no credentials.
# Usage: scripts/fake-deploy.sh <staging|prod>
# SCENARIO=deploy-fail makes the prod deploy exit 1 (set from the pipeline parameter).
set -euo pipefail

target="${1:?usage: fake-deploy.sh <staging|prod>}"
scenario="${SCENARIO:-none}"

echo "[fake-deploy] target=${target} scenario=${scenario} sha=${CIRCLE_SHA1:-local}"
for step in "build release bundle" "run smoke checks" "switch traffic"; do
  echo "[fake-deploy] ${step}..."
  sleep 1
done

if [ "$target" = "prod" ] && [ "$scenario" = "deploy-fail" ]; then
  echo "[fake-deploy] ERROR: simulated production deploy failure (scenario=deploy-fail)" >&2
  exit 1
fi
echo "[fake-deploy] ${target} deploy OK (simulated)"
