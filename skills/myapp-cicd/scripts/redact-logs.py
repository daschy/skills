#!/usr/bin/env python3
"""Collect bounded Compose logs and redact values from the VM environment."""

from __future__ import annotations

import argparse
import subprocess
from pathlib import Path

MAX_BYTES = 1_048_576


def secret_values(path: Path) -> list[str]:
    values: set[str] = set()
    if not path.is_file():
        return []
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        _, value = line.split("=", 1)
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in {"'", '"'}:
            value = value[1:-1]
        if len(value) >= 4:
            values.add(value)
    return sorted(values, key=len, reverse=True)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("name")
    parser.add_argument("since")
    parser.add_argument("lines", type=int)
    parser.add_argument("env_file", nargs="?", default="/mnt/server/vm/.env")
    args = parser.parse_args()

    command = [
        "docker",
        "compose",
        "--env-file",
        args.env_file,
        "logs",
        "--no-color",
        "--since",
        args.since,
        "--tail",
        str(args.lines),
        args.name,
    ]
    process = subprocess.Popen(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    assert process.stdout is not None
    chunks: list[bytes] = []
    total = 0
    while total < MAX_BYTES:
        chunk = process.stdout.read(min(65_536, MAX_BYTES - total))
        if not chunk:
            break
        chunks.append(chunk)
        total += len(chunk)
    truncated = total >= MAX_BYTES
    if truncated:
        process.kill()
    process.wait(timeout=5)
    output = b"".join(chunks).decode("utf-8", errors="replace")
    for secret in secret_values(Path(args.env_file)):
        output = output.replace(secret, "[REDACTED]")
    if truncated:
        output += "\n[logs truncated at 1048576 bytes]\n"
    print(output, end="")
    return 0 if truncated else process.returncode


if __name__ == "__main__":
    raise SystemExit(main())
