#!/usr/bin/env python3
"""Maintain dockerfile/versions.json and the files derived from it.

  versions.py refresh [--check]     Re-download each source, update (or with
                                    --check, verify) the pinned sha256.
  versions.py cgmanifest [--check]  Regenerate (or with --check, verify)
                                    cgmanifest.json from versions.json.
"""
import argparse
import hashlib
import json
import re
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
VERSIONS = HERE / "versions.json"
CGMANIFEST = HERE.parent / "cgmanifest.json"


def load():
    return json.loads(VERSIONS.read_text(encoding="utf-8"))


def resolve_url(entry):
    fields = {k: v for k, v in entry.items() if isinstance(v, str) and k != "url"}
    return re.sub(r"\{(\w+)\}", lambda m: fields[m.group(1)], entry["url"])


def sha256_of(url):
    digest = hashlib.sha256()
    with urllib.request.urlopen(url) as resp:
        while chunk := resp.read(1 << 20):
            digest.update(chunk)
    return digest.hexdigest()


def refresh(check):
    data = load()
    stale = []
    for key, entry in data.items():
        actual = sha256_of(resolve_url(entry))
        if actual != entry["sha256"]:
            stale.append(key)
            print(f"{key}: sha256 {entry['sha256']} -> {actual}")
            entry["sha256"] = actual
    if check:
        return 1 if stale else 0
    if stale:
        VERSIONS.write_text(json.dumps(data, indent=4) + "\n", encoding="utf-8")
    return 0


def build_cgmanifest():
    registrations = []
    for entry in load().values():
        registration = {
            "Component": {
                "Type": "other",
                "Other": {
                    "Name": entry["name"],
                    "Version": entry["version"],
                    "DownloadUrl": resolve_url(entry),
                },
            }
        }
        if entry.get("development_dependency"):
            registration["DevelopmentDependency"] = True
        registrations.append(registration)
    return json.dumps({"Version": 1, "Registrations": registrations}, indent=2) + "\n"


def cgmanifest(check):
    expected = build_cgmanifest()
    if check:
        current = CGMANIFEST.read_text(encoding="utf-8") if CGMANIFEST.exists() else ""
        if current != expected:
            print("cgmanifest.json is out of date; run: python dockerfile/versions.py cgmanifest")
            return 1
        return 0
    CGMANIFEST.write_text(expected, encoding="utf-8", newline="\n")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["refresh", "cgmanifest"])
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    return (refresh if args.command == "refresh" else cgmanifest)(args.check)


if __name__ == "__main__":
    sys.exit(main())
