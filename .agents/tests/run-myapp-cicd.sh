#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
cd "$SCRIPT_DIR/../.."
for test_name in cicd-skill port-policy homarr-sync operations-workflow deployment-workflow preserve-prod-config development-workflow preflight-scope myapp-lib dev-git caddy-routes; do
  bash "$SCRIPT_DIR/test-$test_name.sh"
done

python3 "$SCRIPT_DIR/test-release-eligibility.py"

python3 "$SCRIPT_DIR/test-review-blockers.py"
