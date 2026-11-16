#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

action=${1:-}
name=${2:-}
[[ "$action" == add || "$action" == remove ]] || {
  printf 'Usage: homarr-sync.sh <add|remove> <app-name>\n' >&2
  exit 2
}
myapp_validate_name "$name"

base_url=${HOMARR_URL:?HOMARR_URL is required}
board_name=${HOMARR_BOARD_NAME:?HOMARR_BOARD_NAME is required}
api_key=${HOMARR_API_KEY:?HOMARR_API_KEY is required}
[[ "$base_url" =~ ^https?://[^/]+/?$ && "$board_name" != *$'\n'* && "$api_key" =~ ^[A-Za-z0-9._-]+$ ]] || {
  printf 'Invalid Homarr URL, board name, or API key format\n' >&2
  exit 2
}
myapp_take_homarr_lock
base_url=${base_url%/}
app_url="https://$name.lab.ertola.com"

homarr_request() {
  local method=$1 url=$2 body=${3:-}
  if [[ "$method" == GET ]]; then
    printf 'header = "ApiKey: %s"\n' "$api_key" |
      curl --config - --fail --silent --show-error --max-time 15 --request GET "$url"
  else
    printf 'header = "ApiKey: %s"\n' "$api_key" |
      curl --config - --fail --silent --show-error --max-time 15 \
        --request "$method" --header 'Content-Type: application/json' \
        --data-binary "$body" "$url"
  fi
}

get_apps() {
  homarr_request GET "$base_url/api/apps"
}

get_board() {
  local input
  input=$(jq -nr --arg name "$board_name" '{json:{name:$name}} | @uri')
  homarr_request GET "$base_url/api/trpc/board.getBoardByName?input=$input" |
    jq -ce '.result.data.json | select((.id | type) == "string" and (.sections | type) == "array" and (.items | type) == "array")'
}

apps=$(get_apps)
jq -e 'type == "array"' <<< "$apps" >/dev/null || {
  printf 'Unexpected Homarr app list response\n' >&2
  exit 1
}
board=$(get_board)
app_count=$(jq --arg href "$app_url" '[.[] | select(.href == $href)] | length' <<< "$apps")
if (( app_count > 1 )); then
  printf 'Multiple Homarr apps match %s; refusing to choose one\n' "$app_url" >&2
  exit 1
fi
app_id=$(jq -r --arg href "$app_url" '[.[] | select(.href == $href)][0].id // empty' <<< "$apps")

if [[ "$action" == add ]]; then
  if [[ -z "$app_id" ]]; then
    app_body=$(jq -cn --arg name "$name" --arg href "$app_url" \
      '{name:$name,description:"",iconUrl:($href + "/favicon.ico"),href:$href,pingUrl:null}')
    created=$(homarr_request POST "$base_url/api/apps" "$app_body")
    app_id=$(jq -er '.appId // .id // empty' <<< "$created")
  fi
  if ! jq -e --arg id "$app_id" \
    '[.items[] | select(.kind == "app" and .options.appId == $id)] | length > 0' <<< "$board" >/dev/null; then
    item_body=$(jq -cn --arg board_id "$(jq -r '.id' <<< "$board")" --arg app_id "$app_id" \
      '{boardId:$board_id,kind:"app",options:{appId:$app_id,openInNewTab:true,showTitle:true,pingEnabled:false,descriptionDisplayMode:"tooltip"},integrationIds:[]}')
    homarr_request POST "$base_url/api/boards/items" "$item_body" >/dev/null
  fi
  board=$(get_board)
  jq -e --arg id "$app_id" \
    '[.items[] | select(.kind == "app" and .options.appId == $id)] | length == 1' <<< "$board" >/dev/null || {
    printf 'Homarr MyApps board readback did not contain exactly one tile for %s\n' "$name" >&2
    exit 1
  }
  printf 'Homarr tile ready: %s\n' "$name"
else
  if [[ -n "$app_id" ]]; then
    items=$(jq -c --arg id "$app_id" '[.items[] | select(.kind != "app" or .options.appId != $id)]' <<< "$board")
    existing_count=$(jq --arg id "$app_id" '[.items[] | select(.kind == "app" and .options.appId == $id)] | length' <<< "$board")
    if (( existing_count > 0 )); then
      save_body=$(jq -cn --arg id "$(jq -r '.id' <<< "$board")" \
        --argjson sections "$(jq -c '.sections' <<< "$board")" --argjson items "$items" \
        '{json:{id:$id,sections:$sections,items:$items}}')
      homarr_request POST "$base_url/api/trpc/board.saveBoard" "$save_body" >/dev/null
    fi
    board=$(get_board)
    jq -e --arg id "$app_id" \
      '[.items[] | select(.kind == "app" and .options.appId == $id)] | length == 0' <<< "$board" >/dev/null || {
      printf 'Homarr MyApps board still contains a tile for %s\n' "$name" >&2
      exit 1
    }
  fi
  printf 'Homarr tile absent: %s\n' "$name"
fi
