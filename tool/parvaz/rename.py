#!/usr/bin/env python3
"""Names the app Parvaz in every translation: the values change, the keys stay (`sendHiddify`
is a key the code reads)."""
import glob
import json
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NAMES = {"Hiddify": "Parvaz", "هیدیفای": "پرواز", "هيديفاي": "پرواز"}


def rename(value):
    if isinstance(value, str):
        for old, new in NAMES.items():
            value = value.replace(old, new)
        return value
    if isinstance(value, dict):
        return {k: rename(v) for k, v in value.items()}
    if isinstance(value, list):
        return [rename(v) for v in value]
    return value


def main():
    files = sorted(glob.glob(os.path.join(ROOT, "assets", "translations", "*.i18n.json")))
    for f in files:
        with open(f, encoding="utf-8") as fh:
            data = json.load(fh)
        with open(f, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(rename(data), fh, ensure_ascii=False, indent=2)
            fh.write("\n")
    print(f"renamed in {len(files)} translations")


if __name__ == "__main__":
    main()
