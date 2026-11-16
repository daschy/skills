#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
SYNC="$REPO_ROOT/skills/myapp-cicd/scripts/homarr-sync.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/curl" <<'PY'
#!/usr/bin/env python3
import json
import os
import sys
from pathlib import Path
from urllib.parse import urlparse

args = sys.argv[1:]
config = sys.stdin.read() if "--config" in args else ""
if 'header = "ApiKey: fake.key"' not in config:
    raise SystemExit("API key was not passed through curl config stdin")
method = args[args.index("--request") + 1] if "--request" in args else "GET"
body = args[args.index("--data-binary") + 1] if "--data-binary" in args else "{}"
url = next(value for value in reversed(args) if value.startswith("http"))
path = urlparse(url).path
state_path = Path(os.environ["TEST_HOMARR_STATE"])
state = json.loads(state_path.read_text())

if method == "GET" and path == "/api/apps":
    result = state["apps"]
elif method == "POST" and path == "/api/apps":
    app = json.loads(body)
    app["id"] = app["appId"] = f"app-{app['name']}"
    state["apps"].append(app)
    result = app
elif method == "GET" and path == "/api/trpc/board.getBoardByName":
    result = {"result": {"data": {"json": state["board"]}}}
elif method == "POST" and path == "/api/boards/items":
    item = json.loads(body)
    item["itemId"] = f"tile-{item['options']['appId']}"
    state["board"]["items"].append({
        "id": item["itemId"], "kind": item["kind"], "options": item["options"],
        "layouts": [], "integrationIds": [], "advancedOptions": {},
    })
    result = {"itemId": item["itemId"]}
elif method == "POST" and path == "/api/trpc/board.saveBoard":
    payload = json.loads(body)["json"]
    if payload["id"] != state["board"]["id"]:
        raise SystemExit("wrong board id")
    state["board"]["sections"] = payload["sections"]
    state["board"]["items"] = payload["items"]
    result = {"result": {"data": {"json": None}}}
else:
    raise SystemExit(f"unexpected request: {method} {path}")

state_path.write_text(json.dumps(state))
print(json.dumps(result))
PY
chmod +x "$tmp/curl"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$tmp/flock"
chmod +x "$tmp/flock"

export PATH="$tmp:$PATH"
export TEST_HOMARR_STATE="$tmp/state.json"
export MYAPP_LOCAL_LOCK_DIR="$tmp/locks"
export HOMARR_URL=http://homarr.test
export HOMARR_BOARD_NAME=MyApps
export HOMARR_API_KEY=fake.key
jq -n '{apps:[],board:{id:"board1",name:"MyApps",sections:[{id:"section1",kind:"empty",xOffset:0,yOffset:0}],items:[]}}' > "$TEST_HOMARR_STATE"

bash "$SYNC" add weather
bash "$SYNC" add weather
jq -e '.apps | length == 1' "$TEST_HOMARR_STATE" >/dev/null
jq -e '.board.items | length == 1 and .[0].options.appId == "app-weather"' "$TEST_HOMARR_STATE" >/dev/null

jq '.apps += [{id:"app-other",name:"other",href:"https://other.lab.ertola.com"}] | .board.items += [{id:"tile-other",kind:"app",options:{appId:"app-other"},layouts:[],integrationIds:[],advancedOptions:{}}]' "$TEST_HOMARR_STATE" > "$tmp/updated.json"
mv "$tmp/updated.json" "$TEST_HOMARR_STATE"
bash "$SYNC" remove weather
jq -e '.apps | length == 2 and any(.[]; .id == "app-weather")' "$TEST_HOMARR_STATE" >/dev/null
jq -e '.board.items | length == 1 and .[0].options.appId == "app-other"' "$TEST_HOMARR_STATE" >/dev/null

printf 'PASS Homarr sync idempotent add/remove contract\n'
