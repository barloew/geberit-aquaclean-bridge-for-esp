#!/usr/bin/env python3
"""Triggers of `esphome:` (on_boot, on_loop, on_shutdown) in packages/ must be written as a list.

ESPHome joins the lists of several packages. A package that writes a single block instead replaces the lists of the
others without a word, and their actions are missing from the firmware.
"""
import pathlib
import sys

import yaml


class Loader(yaml.SafeLoader):
    pass


Loader.add_multi_constructor("!", lambda loader, suffix, node: None)

root = pathlib.Path(__file__).resolve().parent.parent
bad = []
seen = 0
for path in sorted((root / "packages").glob("*.yaml")):
    core = (yaml.load(path.read_text(encoding="utf-8"), Loader) or {}).get("esphome") or {}
    for key, value in core.items():
        if key.startswith("on_"):
            seen += 1
            if not isinstance(value, list):
                bad.append(f"{path.relative_to(root)}: esphome.{key} must be a list (start it with '- ')")
if bad:
    print("\n".join(bad))
    sys.exit(1)
print(f"OK: {seen} package triggers are lists.")
