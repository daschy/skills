#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

name=${1:-}
environment=${2:-}
shift 2 || true
myapp_validate_name "$name"
[[ "$environment" == dev || "$environment" == prod ]] || { printf 'Environment must be dev or prod\n' >&2; exit 2; }
since=24h
lines=2000
while [[ $# -gt 0 ]]; do
  case "$1" in
    --since) since=${2:-}; shift 2 ;;
    --lines) lines=${2:-}; shift 2 ;;
    *) printf 'Unknown logs option: %s\n' "$1" >&2; exit 2 ;;
  esac
done
[[ "$since" =~ ^([0-9]+)h$ && "${BASH_REMATCH[1]}" -le 24 ]] || { printf 'Log window must be at most 24h\n' >&2; exit 2; }
[[ "$lines" =~ ^[0-9]+$ && "$lines" -le 2000 ]] || { printf 'Log line cap is 2000\n' >&2; exit 2; }
redactor=$(<"$SCRIPT_DIR/redact-logs.py")
myapp_ssh "$environment" timeout 10s python3 -c "$redactor" "$name" "$since" "$lines" | head -c 1048576
