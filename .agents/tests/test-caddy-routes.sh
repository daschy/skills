#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
ROUTES="$REPO_ROOT/skills/myapp-cicd/scripts/caddy-routes.py"

[[ -f "$ROUTES" ]] || { printf 'FAIL: Caddy route editor missing\n' >&2; exit 1; }
[[ -f "$SCRIPT_DIR/fixtures/Caddyfile" ]] || { printf 'FAIL: Caddyfile fixture missing\n' >&2; exit 1; }

fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
cp "$SCRIPT_DIR/fixtures/Caddyfile" "$fixture/Caddyfile"

if ! rg -Fq '# BEGIN MYAPPS' "$fixture/Caddyfile"; then
  printf 'FAIL: managed marker missing\n' >&2
  exit 1
fi
if ! rg -Fq '# END MYAPPS' "$fixture/Caddyfile"; then
  printf 'FAIL: managed marker end missing\n' >&2
  exit 1
fi

printf 'PASS Caddy route contract\n'

MYAPP_CADDYFILE="$fixture/Caddyfile" python3 "$ROUTES" set weather dev 192.168.0.6 18000 >/dev/null
MYAPP_CADDYFILE="$fixture/Caddyfile" python3 "$ROUTES" set weather prod 192.168.0.5 18000 >/dev/null
rg -Fq '@myapp_weather_dev host weather-dev.lab.ertola.com' "$fixture/Caddyfile"
rg -Fq 'reverse_proxy 192.168.0.6:18000' "$fixture/Caddyfile"
rg -Fq '@myapp_weather_prod host weather.lab.ertola.com' "$fixture/Caddyfile"
rg -Fq 'reverse_proxy 192.168.0.5:18000' "$fixture/Caddyfile"

before_prod=$(cat "$fixture/Caddyfile")
ensure_result=$(MYAPP_CADDYFILE="$fixture/Caddyfile" python3 "$ROUTES" ensure weather prod 192.168.0.99 19000)
rg -Fq '"changed": false' <<< "$ensure_result"
[[ "$(cat "$fixture/Caddyfile")" == "$before_prod" ]]

ensure_dev_result=$(MYAPP_CADDYFILE="$fixture/Caddyfile" python3 "$ROUTES" ensure weather dev 192.168.0.6 18000)
rg -Fq '"changed": false' <<< "$ensure_dev_result"
[[ "$(cat "$fixture/Caddyfile")" == "$before_prod" ]]

ensure_new_result=$(MYAPP_CADDYFILE="$fixture/Caddyfile" python3 "$ROUTES" ensure notes dev 192.168.0.6 18001)
rg -Fq '"changed": true' <<< "$ensure_new_result"
rg -Fq '@myapp_notes_dev host notes-dev.lab.ertola.com' "$fixture/Caddyfile"
MYAPP_CADDYFILE="$fixture/Caddyfile" python3 "$ROUTES" remove notes dev >/dev/null

app_line=$(rg -n '@myapp_weather_dev host' "$fixture/Caddyfile" | cut -d: -f1)
health_line=$(rg -n '@healthz path /healthz' "$fixture/Caddyfile" | head -n1 | cut -d: -f1)
(( app_line < health_line ))

MYAPP_CADDYFILE="$fixture/Caddyfile" python3 "$ROUTES" remove weather dev >/dev/null
if rg -Fq '@myapp_weather_dev host' "$fixture/Caddyfile"; then exit 1; fi
if MYAPP_CADDYFILE="$fixture/Caddyfile" python3 "$ROUTES" remove weather dev | rg -Fq '"changed": true'; then exit 1; fi

python3 - "$fixture/Caddyfile" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
path.write_text(text.replace('# END MYAPPS', '    # unmanaged content\n# END MYAPPS', 1))
PY
if MYAPP_CADDYFILE="$fixture/Caddyfile" python3 "$ROUTES" set notes dev 192.168.0.6 18001; then
  printf 'FAIL: malformed managed Caddy content accepted\n' >&2
  exit 1
fi
