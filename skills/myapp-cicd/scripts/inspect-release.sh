#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

name=${1:-}
requested_version=${2:-}
myapp_validate_name "$name"
if [[ -n "$requested_version" ]]; then
  [[ "$requested_version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || {
    printf 'Version must be strict SemVer: %s\n' "$requested_version" >&2
    exit 1
  }
fi

myapp_login_registry prod
preserve_prod_config=0
if [[ "${3:-}" == --preserve-prod-config ]]; then
  preserve_prod_config=1
  [[ -n "$requested_version" ]] || { printf 'Image-only release requires an explicit version\n' >&2; exit 1; }
  version=$requested_version
else
  [[ $# -le 2 ]] || { printf 'Unknown release inspection option\n' >&2; exit 2; }
  accepted=$(myapp_ssh dev cat "/mnt/apps-my/$name/state/acceptance.json")
  accepted_version=$(myapp_json get .version <<< "$accepted")
  [[ "$accepted_version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || {
    printf 'Accepted version is not strict SemVer: %s\n' "$accepted_version" >&2; exit 1;
  }
  version=${requested_version:-$accepted_version}
fi

manifest_platforms() {
  local raw=$1
  myapp_json platforms <<< "$raw"
}
version_raw=$(myapp_ssh prod docker buildx imagetools inspect --raw "ghcr.io/daschy/$name:$version")
latest_raw=$(myapp_ssh prod docker buildx imagetools inspect --raw "ghcr.io/daschy/$name:latest")
version_digest=$(myapp_ssh prod docker buildx imagetools inspect --format '{{.Manifest.Digest}}' "ghcr.io/daschy/$name:$version")
latest_digest=$(myapp_ssh prod docker buildx imagetools inspect --format '{{.Manifest.Digest}}' "ghcr.io/daschy/$name:latest")
version_platforms=$(manifest_platforms "$version_raw")
latest_platforms=$(manifest_platforms "$latest_raw")
[[ "$version_digest" == "$latest_digest" ]] || { printf 'latest digest differs from requested version\n' >&2; exit 1; }
for required_platform in linux/amd64 linux/arm64; do
  [[ ",$version_platforms," == *",$required_platform,"* ]] || { printf 'Version manifest missing required platform: %s\n' "$required_platform" >&2; exit 1; }
  [[ ",$latest_platforms," == *",$required_platform,"* ]] || { printf 'Latest manifest missing required platform: %s\n' "$required_platform" >&2; exit 1; }
done

bash "$SCRIPT_DIR/dev-git.sh" --repo /mnt/server/workspace -- git fetch origin main >/dev/null
release_commit=$(myapp_ssh dev bash -lc 'cd /mnt/server/workspace && git -c safe.directory=/mnt/server/workspace rev-parse origin/main')
release_tree=$(myapp_ssh dev bash -lc "cd /mnt/server/workspace && git -c safe.directory=/mnt/server/workspace rev-parse origin/main:app-$name")
image_provenance='{}'
release_pr='{}'
if [[ "$preserve_prod_config" == 1 ]]; then
  # Inspect immutable digest, never a mutable tag, for both platform configs.
  image_provenance=$(myapp_ssh prod docker buildx imagetools inspect --format '{{json .Image}}' "ghcr.io/daschy/$name@$version_digest")
  release_commit=$(jq -er '."linux/amd64".config.Labels."org.opencontainers.image.revision"' <<< "$image_provenance")
  [[ "$release_commit" =~ ^[0-9a-f]{40}$ ]] || { printf 'Invalid OCI revision\n' >&2; exit 1; }
  myapp_ssh dev bash -lc "cd /mnt/server/workspace && git merge-base --is-ancestor '$release_commit' origin/main"
  release_tree=$(myapp_ssh dev bash -lc "cd /mnt/server/workspace && git rev-parse '$release_commit:app-$name'")
  source_version=$(myapp_ssh dev bash -lc "cd /mnt/server/workspace && git show '$release_commit:app-$name/VERSION'")
  [[ "$source_version" == "$version" ]] || { printf 'Merged source version differs from requested image\n' >&2; exit 1; }
  prs=$(gh api "repos/daschy/server-myapps/commits/$release_commit/pulls")
  pr_number=$(jq -er --arg commit "$release_commit" '[.[] | select(.merged_at != null and .base.ref == "main" and .merge_commit_sha == $commit)] | if length == 1 then .[0].number else error("Expected one merged source PR") end' <<< "$prs")
  release_pr=$(gh pr view "$pr_number" --repo daschy/server-myapps --json number,url,state,baseRefName,mergeCommit,changedFiles,files)
fi
inspection=$(myapp_json make inspection \
  --name "$name" --version "$version" --release-commit "$release_commit" \
  --release-tree "$release_tree" --version-digest "$version_digest" \
  --latest-digest "$latest_digest" --version-platforms "$version_platforms" \
  --latest-platforms "$latest_platforms")
jq --argjson images "$image_provenance" --argjson pr "$release_pr" '. + {image_provenance:$images,release_pr:$pr}' <<< "$inspection"
