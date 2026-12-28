#!/usr/bin/env python3
"""Check catalog and required static localization references without importing Godot."""
import csv
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "localization" / "ui.csv"
MISSION_DIR = ROOT / "content" / "fixtures"
SOURCE_DIRS = ("app", "presentation", "simulation")
# Diagnostics are not player-facing and are never rendered by the HUD.
NON_UI_KEYS = {"event.ai_profile"}
KEY_LITERAL = re.compile(r'''["']((?:ui|event|ability\.error|unit|status)\.[a-z0-9_.]+)["']''')
PLACEHOLDER = re.compile(r"%(?:\d+\$)?[#0\- +]*\d*(?:\.\d+)?[sdifxXoeEgGc%]")
# A % that does not start a valid placeholder (or an escaped %%) makes
# Godot print "String formatting error" at runtime when the string is
# formatted with arguments, so reject it statically.
STRAY_PERCENT = re.compile(r"%(?!(?:\d+\$)?[#0\- +]*\d*(?:\.\d+)?[sdifxXoeEgGc%])")
# These are composed dynamically from the event/status IDs in the simulation.
DYNAMIC_EVENT_KEYS = {"event.ability_hit", "event.status_applied", "event.enemy_defeated"}


def main() -> int:
    errors = []
    with CATALOG.open(encoding="utf-8", newline="") as stream:
        reader = csv.DictReader(stream)
        if reader.fieldnames != ["keys", "en", "ru"]:
            errors.append("Catalog header must be keys,en,ru")
        entries = {}
        for line, row in enumerate(reader, start=2):
            key = row.get("keys", "")
            if not key or key in entries:
                errors.append(f"Catalog line {line}: empty or duplicated key {key!r}")
                continue
            if None in row or not row.get("en") or not row.get("ru"):
                errors.append(f"Catalog line {line}: malformed or empty translation")
                continue
            if PLACEHOLDER.findall(row["en"]) != PLACEHOLDER.findall(row["ru"]):
                errors.append(f"{key}: en/ru formatting placeholders differ")
            for lang in ("en", "ru"):
                if STRAY_PERCENT.search(row[lang]):
                    errors.append(f"{key}: {lang} contains a stray % that is not a valid placeholder")
            entries[key] = row

    mission_paths = sorted(MISSION_DIR.glob("mission_*.json"))
    if not mission_paths:
        errors.append("No mission fixtures found")
    mission_data = [json.loads(path.read_text(encoding="utf-8")) for path in mission_paths]
    manifest = set()
    required = set(DYNAMIC_EVENT_KEYS)
    for directory in SOURCE_DIRS:
        for path in (ROOT / directory).rglob("*.gd"):
            required.update(KEY_LITERAL.findall(path.read_text(encoding="utf-8")))
    required.difference_update(NON_UI_KEYS)

    def visit(value):
        if isinstance(value, dict):
            for field, item in value.items():
                if field in ("name_key", "title_key", "text_key") and isinstance(item, str) and item:
                    required.add(item)
                if field == "status_id" and isinstance(item, str) and item:
                    required.add("status." + item)
                visit(item)
        elif isinstance(value, list):
            for item in value:
                visit(item)

    for mission in mission_data:
        manifest.update(mission.get("localization_keys", []))
        visit(mission)
    for key in sorted(required - set(entries)):
        errors.append(f"Missing catalog key: {key}")
    for key in sorted(required - manifest):
        errors.append(f"Missing mission manifest key: {key}")
    for key in sorted(manifest - set(entries)):
        errors.append(f"Manifest key has no translation: {key}")
    if errors:
        for error in errors:
            print("FAIL:", error, file=sys.stderr)
        return 1
    print(f"LOCALIZATION_STATIC_OK: {len(required)} required keys, {len(entries)} bilingual catalog entries")
    return 0


if __name__ == "__main__":
    sys.exit(main())
