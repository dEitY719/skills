#!/usr/bin/env python3
"""Patch-bump every version-bearing manifest of one plugin directory."""

import json
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
old = json.loads((root / ".claude-plugin/plugin.json").read_text(encoding="utf-8"))["version"]
m = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)", old)
if not m:
    sys.exit(f"FAIL  {root}: version {old!r} is not plain X.Y.Z; bump it by hand")
new = f"{m[1]}.{m[2]}.{int(m[3]) + 1}"

json_value = rf'("version"\s*:\s*"){re.escape(old)}"'
sites = {
    f: (json_value, rf'\g<1>{new}"')
    for f in (
        ".claude-plugin/plugin.json",
        ".claude-plugin/marketplace.json",
        ".codex-plugin/plugin.json",
        ".kimi-plugin/plugin.json",
        "gemini-extension.json",
        "package.json",
    )
}
sites[".hermes-plugin/plugin.yaml"] = (rf"(?m)^(version:\s*){re.escape(old)}$", rf"\g<1>{new}")

for rel, (pattern, repl) in sites.items():
    path = root / rel
    if not path.exists():
        continue
    text, count = re.subn(pattern, repl, path.read_text(encoding="utf-8"))
    if not count:
        sys.exit(f"FAIL  {path}: version {old} not found")
    path.write_text(text, encoding="utf-8")
# Multi-plugin repo: the marketplace sits one level up, one entry per plugin.
outer = root.parent / ".claude-plugin/marketplace.json"
if outer.exists():
    pattern = rf'("name"\s*:\s*"{re.escape(root.name)}"[^{{}}]*?"version"\s*:\s*"){re.escape(old)}"'
    text, count = re.subn(pattern, rf'\g<1>{new}"', outer.read_text(encoding="utf-8"))
    if not count:
        sys.exit(f"FAIL  {outer}: {root.name} {old} not found")
    outer.write_text(text, encoding="utf-8")

print(f"ok    {root.name} {old} -> {new}")
