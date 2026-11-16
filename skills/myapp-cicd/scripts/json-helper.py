#!/usr/bin/env python3
"""Small, dependency-free JSON helper for the MyApp workflow."""

from __future__ import annotations

import argparse
import json
import sys
from typing import Any


def read_json() -> Any:
    try:
        return json.load(sys.stdin)
    except (json.JSONDecodeError, TypeError) as exc:
        raise SystemExit(f"invalid JSON: {exc}") from exc


def write_json(value: Any) -> None:
    json.dump(value, sys.stdout, separators=(",", ":"))
    sys.stdout.write("\n")


def path_value(document: Any, path: str) -> Any:
    current = document
    for part in path.lstrip(".").split("."):
        if not part:
            continue
        if not isinstance(current, dict) or part not in current:
            return None
        current = current[part]
    return current


def scalar(value: Any, empty: bool) -> None:
    if value is None:
        if empty:
            return
        print("null")
    elif isinstance(value, (dict, list)):
        write_json(value)
    else:
        print(str(value).lower() if isinstance(value, bool) else value)


def require_string(document: dict[str, Any], key: str) -> bool:
    return isinstance(document.get(key), str)


def is_port(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and value > 0


def document_port(document: dict[str, Any], key: str) -> Any:
    """Read a canonical port, accepting the old single-port field."""
    value = document.get(key)
    if is_port(value):
        return value
    return document.get("port") if is_port(document.get("port")) else None


def is_public_root_path(value: Any) -> bool:
    return (
        isinstance(value, str)
        and value.startswith("/")
        and not any(character.isspace() for character in value)
        and "?" not in value
        and "#" not in value
        and ".." not in value.split("/")
    )


def validate(kind: str, name: str) -> None:
    document = read_json()
    if not isinstance(document, dict) or document.get("name") != name:
        raise SystemExit(1)
    required: dict[str, tuple[str, ...]] = {
        "candidate": ("commit", "tree", "branch"),
        "acceptance": (
            "accepted_commit", "app_tree", "version", "config_sha256",
            "public_health_marker", "public_root_marker", "public_root_path",
        ),
        "release": (
            "version", "digest", "platforms", "caddy_original",
            "public_health_marker", "public_root_marker", "public_root_path",
        ),
        "rollback": (
            "version", "digest", "caddy_original",
            "public_health_marker", "public_root_marker", "public_root_path",
        ),
    }
    keys = required.get(kind)
    if keys is None or any(not require_string(document, key) for key in keys if key != "platforms"):
        raise SystemExit(1)
    if kind == "candidate" or kind == "acceptance":
        if not is_port(document_port(document, "dev_port")):
            raise SystemExit(1)
    if kind == "release":
        if not is_port(document_port(document, "dev_port")):
            raise SystemExit(1)
        if "prod_port" in document and document["prod_port"] is not None and not is_port(document["prod_port"]):
            raise SystemExit(1)
    if kind == "release" and not isinstance(document.get("platforms"), list):
        raise SystemExit(1)
    if kind in {"acceptance", "release", "rollback"}:
        for key in ("public_health_marker", "public_root_marker"):
            if not isinstance(document.get(key), str) or not document[key]:
                raise SystemExit(1)
        if not is_public_root_path(document.get("public_root_path")):
            raise SystemExit(1)
    if kind in {"release", "rollback"} and "backup_dir" in document and not isinstance(document["backup_dir"], str):
        raise SystemExit(1)


def make_document(kind: str, args: argparse.Namespace) -> None:
    dev_port = args.dev_port or args.port
    prod_port = args.prod_port or (args.port if kind == "state" else 0)
    if kind == "candidate":
        document = {
            "schema": 1,
            "name": args.name,
            "commit": args.commit,
            "tree": args.tree,
            "image": args.image,
            "dev_port": dev_port,
            "branch": args.branch,
            "public_health_marker": args.public_health_marker or None,
            "public_root_marker": args.public_root_marker or None,
            "public_root_path": args.public_root_path or "/",
        }
    elif kind == "acceptance":
        document = {
            "schema": 1,
            "name": args.name,
            "accepted_commit": args.commit,
            "app_tree": args.tree,
            "version": args.version,
            "config_sha256": args.config,
            "dev_port": dev_port,
            "accepted_at": args.accepted,
            "public_health_marker": args.public_health_marker or None,
            "public_root_marker": args.public_root_marker or None,
            "public_root_path": args.public_root_path or "/",
        }
    elif kind == "inspection":
        document = {
            "name": args.name,
            "version": args.version,
            "release_commit": args.release_commit,
            "release_tree": args.release_tree,
            "version_digest": args.version_digest,
            "latest_digest": args.latest_digest,
            "version_platforms": args.version_platforms,
            "latest_platforms": args.latest_platforms,
        }
    elif kind == "release":
        document = {
            "name": args.name,
            "version": args.version,
            "accepted_commit": args.accepted_commit,
            "release_commit": args.release_commit,
            "app_tree": args.app_tree,
            "config_sha256": args.config_sha256,
            "digest": args.digest,
            "platforms": args.platforms.split(",") if args.platforms else [],
            "dev_port": dev_port,
            "public_health_marker": args.public_health_marker or None,
            "public_root_marker": args.public_root_marker or None,
            "public_root_path": args.public_root_path or "/",
        }
        if prod_port:
            document["prod_port"] = prod_port
        if args.backup_dir:
            document["backup_dir"] = args.backup_dir
    elif kind == "status":
        document = {
            "name": args.name,
            "environment": args.environment,
            "hostname": args.hostname,
            "dns": args.dns,
            "caddy_route": args.route,
            "deployment": json.loads(args.record),
            "container": json.loads(args.state),
        }
    elif kind == "state":
        document = {
            "schema": 1,
            "name": args.name,
            "version": args.version,
            "accepted_commit": args.accepted,
            "release_commit": args.release,
            "app_tree": args.tree,
            "image": args.image,
            "digest": args.digest,
            "platforms": json.loads(args.platforms),
            "deployed_at": args.deployed,
            "config_sha256": args.config,
            "dev_port": dev_port,
            "prod_port": prod_port,
            "previous_version": args.previous_version or None,
            "previous_digest": args.previous_digest or None,
            "public_health_marker": args.public_health_marker or None,
            "public_root_marker": args.public_root_marker or None,
            "previous_public_health_marker": args.previous_public_health_marker or None,
            "previous_public_root_marker": args.previous_public_root_marker or None,
            "public_root_path": args.public_root_path or "/",
            "previous_public_root_path": args.previous_public_root_path or None,
            "homarr_sync": args.homarr_status or "not-attempted",
        }
    elif kind == "rollback-pending":
        document = {
            "schema": 1,
            "name": args.name,
            "version": args.version,
            "digest": args.digest,
            "caddy_original": args.caddy_original,
            "backup_dir": args.backup_dir,
            "public_health_marker": args.public_health_marker or None,
            "public_root_marker": args.public_root_marker or None,
            "public_root_path": args.public_root_path or "/",
        }
    else:
        raise SystemExit(f"unknown document kind: {kind}")
    write_json(document)



def merged_release(name: str, version: str) -> None:
    """Image-only policy: production baseline, explicit approval and merged OCI source."""
    import os
    import re

    def require(ok: bool, message: str) -> None:
        if not ok:
            raise SystemExit(message)

    def semver(value: str) -> tuple[int, ...]:
        require(isinstance(value, str) and re.fullmatch(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", value) is not None,
                "Version must be strict SemVer")
        return tuple(map(int, value.split('.')))

    require(os.environ.get('MYAPP_DEPLOY_APPROVED') == '1', 'Explicit deployment approval is required')
    baseline = read_json()
    require(isinstance(baseline, dict) and baseline.get('name') == name, 'Missing production baseline')
    require(semver(version) > semver(baseline.get('version')), 'Image-only release must be newer than production')
    for key, pattern in [('config_sha256', r'[0-9a-f]{64}'), ('digest', r'sha256:[0-9a-f]{64}')]:
        require(isinstance(baseline.get(key), str) and re.fullmatch(pattern, baseline[key]) is not None,
                'Invalid production baseline ' + key)
    require(is_port(document_port(baseline, 'dev_port')) and is_port(document_port(baseline, 'prod_port')),
            'Missing production baseline ports')
    require(all(isinstance(baseline.get(k), str) and baseline[k] for k in ('public_health_marker', 'public_root_marker'))
            and is_public_root_path(baseline.get('public_root_path')), 'Missing production identity markers')
    commit = os.environ.get('MYAPP_RELEASE_COMMIT', '')
    tree = os.environ.get('MYAPP_RELEASE_TREE', '')
    require(re.fullmatch(r'[0-9a-f]{40}', commit) is not None and re.fullmatch(r'[0-9a-f]{40}', tree) is not None,
            'Invalid merged release source identity')
    digest = os.environ.get('MYAPP_VERSION_DIGEST', '')
    require(re.fullmatch(r'sha256:[0-9a-f]{64}', digest) is not None, 'Invalid immutable image digest')
    require(digest == os.environ.get('MYAPP_LATEST_DIGEST'), 'latest does not point to approved version digest')
    platforms = ['linux/amd64', 'linux/arm64']
    for key in ('MYAPP_VERSION_PLATFORMS', 'MYAPP_LATEST_PLATFORMS'):
        require(set(platforms) <= set(os.environ.get(key, '').split(',')), 'Missing required image platform')
    pr = json.loads(os.environ.get('MYAPP_RELEASE_PR_JSON', '{}'))
    files = pr.get('files')
    require(pr.get('state') == 'MERGED' and pr.get('baseRefName') == 'main'
            and pr.get('mergeCommit', {}).get('oid') == commit
            and isinstance(pr.get('number'), int) and pr['number'] > 0
            and pr.get('url') == f"https://github.com/daschy/server-myapps/pull/{pr['number']}"
            and isinstance(files, list) and bool(files)
            and type(pr.get('changedFiles')) is int and pr['changedFiles'] == len(files)
            and all(isinstance(file, dict) and isinstance(file.get('path'), str)
                    and file['path'].startswith(f'app-{name}/') for file in files),
            'Release source must be an app-changing merged PR to main')
    images = json.loads(os.environ.get('MYAPP_IMAGE_PROVENANCE', '{}'))
    expected = {'org.opencontainers.image.revision': commit, 'org.opencontainers.image.version': version,
                'org.opencontainers.image.source': 'https://github.com/daschy/server-myapps',
                'io.ertola.myapp.app-tree': tree, 'io.ertola.myapp.name': name}
    for platform in platforms:
        labels = images.get(platform, {}).get('config', {}).get('Labels', {})
        require(all(labels.get(k) == v for k, v in expected.items()), 'OCI provenance mismatch for ' + platform)
    document = {k: baseline[k] for k in ('name', 'config_sha256', 'public_health_marker', 'public_root_marker', 'public_root_path')}
    document.update(version=version, accepted_commit=None, release_commit=commit, app_tree=tree,
                    digest=digest, platforms=platforms, dev_port=document_port(baseline, 'dev_port'),
                    prod_port=document_port(baseline, 'prod_port'), preserve_prod_config=True,
                    release_provenance={'policy': 'merged-approved-image-only', 'pr': pr['url'],
                                        'baseline_version': baseline['version'], 'baseline_digest': baseline['digest']})
    write_json(document)


def main() -> None:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)

    get = sub.add_parser("get")
    get.add_argument("path")
    get.add_argument("--empty", action="store_true")

    check = sub.add_parser("validate")
    check.add_argument("kind", choices=["candidate", "acceptance", "release", "rollback"])
    check.add_argument("name")

    platforms = sub.add_parser("platforms")

    transform = sub.add_parser("set-caddy")
    transform.add_argument("caddy_original")
    transform.add_argument("backup_dir")

    prod_port = sub.add_parser("set-prod-port")
    prod_port.add_argument("value", type=int)

    rollback = sub.add_parser("rollback-record")
    rollback.add_argument("version")
    rollback.add_argument("digest")

    public_markers = sub.add_parser("set-public-markers")
    public_markers.add_argument("health_marker")
    public_markers.add_argument("root_marker")
    public_markers.add_argument("root_path", nargs="?", default="/")

    make = sub.add_parser("make")
    make.add_argument("kind", choices=["candidate", "acceptance", "inspection", "release", "status", "state", "rollback-pending"])
    for option in ("name", "branch", "commit", "tree", "app-tree", "image", "version", "config", "accepted", "accepted-commit", "release", "release-commit", "release-tree", "version-digest", "latest-digest", "version-platforms", "latest-platforms", "digest", "platforms", "deployed", "previous-version", "previous-digest", "public-health-marker", "public-root-marker", "public-root-path", "previous-public-health-marker", "previous-public-root-marker", "previous-public-root-path", "backup-dir", "homarr-status", "environment", "hostname", "dns", "route", "record", "state", "config-sha256", "caddy-original"):
        make.add_argument(f"--{option}", dest=option.replace("-", "_"), default="")
    make.add_argument("--dev-port", type=int, default=0)
    make.add_argument("--prod-port", type=int, default=0)
    make.add_argument("--port", type=int, default=0)

    merged = sub.add_parser("merged-release")
    merged.add_argument("name")
    merged.add_argument("version")

    args = parser.parse_args()
    if args.command == "merged-release":
        merged_release(args.name, args.version)
    elif args.command == "get":
        scalar(path_value(read_json(), args.path), args.empty)
    elif args.command == "validate":
        validate(args.kind, args.name)
    elif args.command == "platforms":
        document = read_json()
        values = {
            f"{item.get('platform', {}).get('os')}/{item.get('platform', {}).get('architecture')}"
            for item in document.get("manifests", [])
            if item.get("platform", {}).get("os") == "linux"
        }
        print(",".join(sorted(values)))
    elif args.command == "set-caddy":
        document = read_json()
        document["caddy_original"] = args.caddy_original
        document["backup_dir"] = args.backup_dir
        write_json(document)
    elif args.command == "set-prod-port":
        document = read_json()
        if not is_port(args.value):
            raise SystemExit(1)
        document["prod_port"] = args.value
        write_json(document)
    elif args.command == "set-public-markers":
        document = read_json()
        document["public_health_marker"] = args.health_marker
        document["public_root_marker"] = args.root_marker
        document["public_root_path"] = args.root_path
        write_json(document)
    elif args.command == "rollback-record":
        document = read_json()
        current_health_marker = document.get("public_health_marker")
        current_root_marker = document.get("public_root_marker")
        current_root_path = document.get("public_root_path")
        previous_health_marker = document.get("previous_public_health_marker")
        previous_root_marker = document.get("previous_public_root_marker")
        previous_root_path = document.get("previous_public_root_path")
        document["previous_version"] = document.get("version")
        document["previous_digest"] = document.get("digest")
        document["previous_public_health_marker"] = current_health_marker
        document["previous_public_root_marker"] = current_root_marker
        document["previous_public_root_path"] = current_root_path
        # Only version/digest and public identity were saved for the previous
        # release. Current commit/tree/approval evidence cannot describe it.
        # Runtime rollback still verifies the recorded immutable digest, health
        # and public markers; unknown historical source evidence is explicit.
        for key in ("accepted_commit", "release_commit", "app_tree", "release_provenance"):
            document[key] = None
        document["provenance_status"] = "unavailable"
        document["version"] = args.version
        document["digest"] = args.digest
        document["public_health_marker"] = previous_health_marker
        document["public_root_marker"] = previous_root_marker
        document["public_root_path"] = previous_root_path or "/"
        if not is_port(document.get("prod_port")) and is_port(document.get("port")):
            document["prod_port"] = document["port"]
        image = document.get("image", "")
        if image.endswith(":latest"):
            document["image"] = image[:-len(":latest")] + ":" + args.version
        document["platforms"] = ["linux/amd64", "linux/arm64"]
        write_json(document)
    else:
        make_document(args.kind, args)


if __name__ == "__main__":
    main()
