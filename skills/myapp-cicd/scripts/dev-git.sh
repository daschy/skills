#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' \
    'Usage: dev-git.sh [options] -- <git arguments...>' \
    '' \
    'Options:' \
    '  --repo PATH              Dev-VM checkout path' \
    '                           default: /mnt/server/workspace' \
    '  --github-repo OWNER/REPO GitHub repository' \
    '                           default: daschy/server-myapps' \
    '  --remote NAME            Remote to map temporarily to HTTPS' \
    '                           default: origin'
}

repo_path="${DEV_GIT_REPO:-/mnt/server/workspace}"
github_repo="${DEV_GIT_GITHUB_REPO:-daschy/server-myapps}"
remote_name="${DEV_GIT_REMOTE_NAME:-origin}"
relay_port="${DEV_GIT_RELAY_PORT:-}"
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)

while (($#)); do
  case "$1" in
    --repo)
      repo_path="${2:?missing value for --repo}"
      shift 2
      ;;
    --github-repo)
      github_repo="${2:?missing value for --github-repo}"
      shift 2
      ;;
    --remote)
      remote_name="${2:?missing value for --remote}"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown wrapper option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

# Also permit: dev-git.sh git push ...
if [[ "${1:-}" == git ]]; then
  shift
fi

(($# > 0)) || {
  printf 'No Git arguments supplied.\n' >&2
  usage >&2
  exit 2
}

[[ "$github_repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || {
  printf 'Invalid GitHub repository: %s\n' "$github_repo" >&2
  exit 2
}

[[ "$remote_name" =~ ^[A-Za-z0-9_.-]+$ ]] || {
  printf 'Invalid Git remote name: %s\n' "$remote_name" >&2
  exit 2
}

source "$SCRIPT_DIR/myapp-lib.sh"

github_token=${GH_TOKEN:-${GITHUB_TOKEN:-}}
[[ -n "$github_token" ]] || {
  printf 'Harness must provide GH_TOKEN or GITHUB_TOKEN.\n' >&2
  exit 1
}

# Serialize Git operations using the existing local lock mechanism.
myapp_take_local_lock dev-git

if [[ -z "$relay_port" ]]; then
  relay_port="$({
    python3 -c '
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
'
  })"
fi

[[ "$relay_port" =~ ^[0-9]+$ ]] || {
  printf 'Invalid relay port: %s\n' "$relay_port" >&2
  exit 2
}

token_path="/$(python3 -c '
import secrets
print(secrets.token_urlsafe(24))
')"

relay_pid=

cleanup() {
  unset GITHUB_TOKEN

  if [[ -n "${relay_pid:-}" ]]; then
    kill "$relay_pid" 2>/dev/null || true
    wait "$relay_pid" 2>/dev/null || true
  fi
}

trap cleanup EXIT

# One-shot local HTTP relay. The token stays in process memory and is fetched
# once by the dev VM through the SSH reverse tunnel; it is never placed in the
# SSH command or Git config.
TOKEN_PATH="$token_path" \
PORT="$relay_port" \
GITHUB_TOKEN="$github_token" \
python3 - >/dev/null 2>&1 <<'PY' &
import os
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

TOKEN_PATH = os.environ["TOKEN_PATH"]
TOKEN = os.environ["GITHUB_TOKEN"].encode()
PORT = int(os.environ["PORT"])


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != TOKEN_PATH:
            self.send_response(404)
            self.end_headers()
            return

        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(len(TOKEN)))
        self.end_headers()
        self.wfile.write(TOKEN)

        threading.Thread(
            target=self.server.shutdown,
            daemon=True,
        ).start()

    def log_message(self, *_args):
        pass


HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
PY

relay_pid=$!

python3 - "$relay_port" <<'PY'
import socket
import sys
import time

port = int(sys.argv[1])

for _ in range(50):
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=0.2):
            break
    except OSError:
        time.sleep(0.1)
else:
    raise SystemExit("GitHub token relay did not start")
PY

remote_url="https://github.com/${github_repo}.git"

remote_script='
set -euo pipefail

repo_path=$1
github_repo=$2
remote_name=$3
remote_url=$4
relay_host=$5
relay_port=$6
token_path=$7
shift 7

cd -- "$repo_path"

GITHUB_TOKEN="$(
  curl --fail --silent --show-error --max-time 20 \
    "http://${relay_host}:${relay_port}${token_path}"
)"

export GITHUB_TOKEN
export GITHUB_REPO="$github_repo"

# Git invokes this helper only for HTTPS access to the selected GitHub repo.
helper='\''!f() {
  action=${1:-get}
  protocol=
  host=
  path=

  while IFS="=" read -r key value; do
    case "$key" in
      protocol) protocol=$value ;;
      host) host=$value ;;
      path) path=$value ;;
    esac
  done

  if [ "$action" = get ] &&
     [ "$protocol" = https ] &&
     [ "$host" = github.com ]; then
    case "$path" in
      "$GITHUB_REPO"|"$GITHUB_REPO.git"|"/$GITHUB_REPO"|"/$GITHUB_REPO.git")
        printf "username=x-access-token\npassword=%s\n" "$GITHUB_TOKEN"
        ;;
    esac
  fi
}; f'\''

exec git \
  -c "url.${remote_url}.insteadOf=git@github.com:${github_repo}.git" \
  -c "url.${remote_url}.insteadOf=ssh://git@github.com/${github_repo}.git" \
  -c "remote.${remote_name}.url=${remote_url}" \
  -c "remote.${remote_name}.pushurl=${remote_url}" \
  -c credential.useHttpPath=true \
  -c credential.helper= \
  -c "credential.helper=${helper}" \
  "$@"
'

myapp_ssh_reverse dev "127.0.0.1:${relay_port}:127.0.0.1:${relay_port}" \
  bash -lc "$remote_script" \
  -- \
  "$repo_path" \
  "$github_repo" \
  "$remote_name" \
  "$remote_url" \
  127.0.0.1 \
  "$relay_port" \
  "$token_path" \
  "$@"
