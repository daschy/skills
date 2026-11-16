#!/usr/bin/env bash
set -euo pipefail

[[ $# -ge 1 && $# -le 3 ]] || {
  printf 'Usage: %s NAME [BASE_COMMIT] [--check-registry]\n' "$0" >&2
  exit 2
}

name=$1
shift
base_commit=''
check_registry=0
for argument in "$@"; do
  case "$argument" in
    --check-registry) check_registry=1 ;;
    *)
      [[ -z "$base_commit" ]] || {
        printf 'Only one base commit is allowed\n' >&2
        exit 2
      }
      base_commit=$argument
      ;;
  esac
done

[[ "$name" =~ ^[a-z][a-z0-9-]{0,31}$ ]] || {
  printf 'Invalid MyApp name: %s\n' "$name" >&2
  exit 1
}

repo_root=${MYAPPS_REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../" && pwd -P)}
app_dir="$repo_root/app-$name"
[[ -d "$app_dir" ]] || {
  printf 'Missing app directory: %s\n' "$app_dir" >&2
  exit 1
}

for required in app.yaml VERSION Dockerfile compose.template.yml config pipeline/test.sh pipeline/build.sh tests; do
  [[ -e "$app_dir/$required" ]] || {
    printf 'Missing %s in app-%s\n' "$required" "$name" >&2
    exit 1
  }
done

fixed_platform_from=$(if command -v rg >/dev/null 2>&1; then
  rg -n -- '^[[:space:]]*FROM[[:space:]]+--platform=linux/(amd64|arm64)(/v[0-9]+)?([[:space:]]|$)' "$app_dir/Dockerfile" || true
else
  grep -En -- '^[[:space:]]*FROM[[:space:]]+--platform=linux/(amd64|arm64)(/v[0-9]+)?([[:space:]]|$)' "$app_dir/Dockerfile" || true
fi)
[[ -z "$fixed_platform_from" ]] || {
  printf 'Dockerfile must not pin FROM to one architecture: %s\n' "$fixed_platform_from" >&2
  exit 1
}

yaml_field() {
  local field=$1
  awk -F: -v field="$field" '$1 ~ "^[[:space:]]*" field "[[:space:]]*$" { value=$2; sub(/^[[:space:]]+/, "", value); sub(/[[:space:]]+$/, "", value); print value; exit }' "$app_dir/app.yaml"
}

contains_literal() {
  local needle=$1
  local path=$2
  if command -v rg >/dev/null 2>&1; then
    rg -Fq -- "$needle" "$path"
  else
    grep -Fq -- "$needle" "$path"
  fi
}

schema=$(yaml_field schema)
yaml_name=$(yaml_field name)
container_port=$(yaml_field container_port)
health_path=$(yaml_field health_path)
[[ "$schema" == 1 ]] || { printf 'app.yaml schema must be 1\n' >&2; exit 1; }
[[ "$yaml_name" == "$name" ]] || { printf 'app.yaml name mismatch: %s\n' "$yaml_name" >&2; exit 1; }
[[ "$container_port" =~ ^[0-9]+$ && "$container_port" -ge 1 && "$container_port" -le 65535 ]] || {
  printf 'container_port must be between 1 and 65535\n' >&2
  exit 1
}
[[ "$health_path" == /healthz ]] || { printf 'health_path must be /healthz\n' >&2; exit 1; }

version=$(tr -d '[:space:]' < "$app_dir/VERSION")
[[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || {
  printf 'VERSION must be strict SemVer: %s\n' "$version" >&2
  exit 1
}

if [[ -n "$base_commit" ]]; then
  git -C "$repo_root" rev-parse --verify "$base_commit^{commit}" >/dev/null
  base_version=$(git -C "$repo_root" show "$base_commit:app-$name/VERSION" 2>/dev/null | tr -d '[:space:]' || true)
  if [[ -n "$base_version" ]]; then
    IFS=. read -r base_major base_minor base_patch <<< "$base_version"
    IFS=. read -r major minor patch <<< "$version"
    if (( major < base_major || (major == base_major && minor < base_minor) || (major == base_major && minor == base_minor && patch <= base_patch) )); then
      printf 'VERSION %s must be greater than base %s\n' "$version" "$base_version" >&2
      exit 1
    fi
  fi
fi

contains_literal '__APP_NAME__' "$app_dir/compose.template.yml" || {
  printf 'compose template missing __APP_NAME__\n' >&2
  exit 1
}
contains_literal '__IMAGE__' "$app_dir/compose.template.yml" || {
  printf 'compose template missing __IMAGE__\n' >&2
  exit 1
}
for logging_option in 'logging:' 'max-size:' 'max-file:'; do
  contains_literal "$logging_option" "$app_dir/compose.template.yml" || {
    printf 'compose template missing %s\n' "$logging_option" >&2
    exit 1
  }
done
bash -n "$app_dir/pipeline/test.sh" "$app_dir/pipeline/build.sh"

if (( check_registry )); then
  image="ghcr.io/daschy/$name:$version"
  if docker manifest inspect "$image" >/dev/null 2>&1; then
    printf 'Semantic-version image already exists: %s\n' "$image" >&2
    exit 1
  fi
fi

printf '{"name":"%s","version":"%s","container_port":%s,"health_path":"%s"}\n' \
  "$name" "$version" "$container_port" "$health_path"
