#!/usr/bin/env python3
"""Safely manage the Zosia-owned Caddy route block."""

from __future__ import annotations

import argparse
import ipaddress
import json
import os
import re
import shutil
import tempfile
from pathlib import Path

START = "# BEGIN MYAPPS"
END = "# END MYAPPS"
ENTRY_RE = re.compile(
    r"^\s*@myapp_(?P<name>[a-z][a-z0-9-]{0,31})_(?P<env>dev|prod) host (?P<host>\S+)\n"
    r"\s*handle @myapp_(?P=name)_(?P=env) \{\n"
    r"\s*reverse_proxy (?P<target>\S+)\n\s*\}\s*$",
    re.MULTILINE,
)


def expected_hostname(name: str, environment: str) -> str:
    return f"{name}-dev.lab.ertola.com" if environment == "dev" else f"{name}.lab.ertola.com"


def validate_name(name: str) -> None:
    if not re.fullmatch(r"[a-z][a-z0-9-]{0,31}", name):
        raise SystemExit(f"invalid MyApp name: {name}")
    if name in {"caddy", "pihole", "homarr", "workspace", "myapps", "server"}:
        raise SystemExit(f"reserved MyApp name: {name}")


def validate_target(host: str, port: int) -> str:
    if not 1 <= port <= 65535:
        raise SystemExit(f"invalid port: {port}")
    try:
        ipaddress.ip_address(host)
    except ValueError:
        if not re.fullmatch(r"[A-Za-z0-9.-]+", host):
            raise SystemExit(f"invalid VM host: {host}")
    return f"{host}:{port}"


def split_file(path: Path) -> tuple[str, str, str, str, str]:
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines(keepends=True)
    start_lines = [index for index, line in enumerate(lines) if START in line]
    end_lines = [index for index, line in enumerate(lines) if END in line]
    if len(start_lines) != 1 or len(end_lines) != 1:
        raise SystemExit("Caddyfile must contain exactly one MYAPPS marker pair")
    start, end = start_lines[0], end_lines[0]
    if end <= start:
        raise SystemExit("invalid MYAPPS marker order")
    return "".join(lines[:start]), lines[start], "".join(lines[start + 1 : end]), lines[end], "".join(lines[end + 1 :])


def parse_entries(managed: str) -> dict[tuple[str, str], tuple[str, str]]:
    entries: dict[tuple[str, str], tuple[str, str]] = {}
    cursor = 0
    for match in ENTRY_RE.finditer(managed):
        if managed[cursor : match.start()].strip():
            raise SystemExit("unrecognized content inside MYAPPS marker block")
        key = (match.group("name"), match.group("env"))
        if match.group("host") != expected_hostname(*key):
            raise SystemExit(f"managed Caddy route has an unexpected hostname: {key[0]} {key[1]}")
        if key in entries:
            raise SystemExit(f"duplicate managed Caddy route: {key[0]} {key[1]}")
        entries[key] = (match.group("host"), match.group("target"))
        cursor = match.end()
    if managed[cursor:].strip():
        raise SystemExit("unrecognized content inside MYAPPS marker block")
    return entries


def render_entries(entries: dict[tuple[str, str], tuple[str, str]]) -> str:
    rendered: list[str] = []
    for (name, environment), (hostname, target) in sorted(entries.items()):
        matcher = f"myapp_{name}_{environment}"
        rendered.extend(
            [
                f"    @{matcher} host {hostname}",
                f"    handle @{matcher} {{",
                f"        reverse_proxy {target}",
                "    }",
            ]
        )
        rendered.append("")
    return "\n".join(rendered).rstrip()


def write_atomic(path: Path, text: str) -> None:
    backup = path.with_name(path.name + ".bak")
    shutil.copy2(path, backup)
    descriptor, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            handle.write(text)
        os.chmod(temporary, path.stat().st_mode & 0o777)
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=("set", "ensure", "remove"))
    parser.add_argument("name")
    parser.add_argument("environment", choices=("dev", "prod"))
    parser.add_argument("host", nargs="?")
    parser.add_argument("port", nargs="?", type=int)
    args = parser.parse_args()
    validate_name(args.name)
    if args.command in {"set", "ensure"} and (args.host is None or args.port is None):
        parser.error(f"{args.command} requires HOST PORT")
    path = Path(os.environ.get("MYAPP_CADDYFILE", "/mnt/caddy/Caddyfile"))
    before, start_line, managed, end_line, after = split_file(path)
    entries = parse_entries(managed)
    key = (args.name, args.environment)
    target = None
    if args.command in {"set", "ensure"}:
        target = validate_target(args.host, args.port)
    if args.command == "set":
        entries[key] = (expected_hostname(args.name, args.environment), target)
    elif args.command == "ensure":
        if key in entries:
            print(json.dumps({"changed": False, "name": args.name, "environment": args.environment}))
            return
        entries[key] = (expected_hostname(args.name, args.environment), target)
    else:
        entries.pop(key, None)
    new_text = before + start_line
    rendered = render_entries(entries)
    if rendered:
        new_text += rendered + "\n"
    new_text += end_line + after
    old_text = path.read_text(encoding="utf-8")
    changed = new_text != old_text
    if changed:
        write_atomic(path, new_text)
    print(json.dumps({"changed": changed, "name": args.name, "environment": args.environment}))


if __name__ == "__main__":
    main()
