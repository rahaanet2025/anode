#!/usr/bin/env python3
"""Applies AnodE's changes to upstream files (tool/anode/patches*.json): exact text replacements,
each of which must match once, so a merge from upstream that moved the text stops the build
instead of building something half changed. Run twice, it changes nothing the second time.

Each patches*.json is a list of {"file", "old", "new"}, applied in order, the files in name order. Line ends are compared as LF
and kept as the file has them (a Windows checkout has CRLF)."""
import glob
import json
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def main():
    patches = []
    for name in sorted(glob.glob(os.path.join(ROOT, "tool", "anode", "patches*.json"))):
        with open(name, encoding="utf-8") as f:
            patches += json.load(f)
    texts, crlf = {}, {}
    for p in patches:
        name = p["file"]
        if name not in texts:
            with open(os.path.join(ROOT, name), encoding="utf-8", newline="") as f:
                raw = f.read()
            crlf[name] = "\r\n" in raw
            texts[name] = raw.replace("\r\n", "\n")
        text = texts[name]
        old, new = p["old"], p["new"]
        if text.count(old) == 1 and not (old in new and new in text):
            texts[name] = text.replace(old, new)
        elif new in text:
            pass  # applied before
        else:
            sys.exit(f"patch does not apply to {name}: {old[:120]!r}")
    for name, text in texts.items():
        if crlf[name]:
            text = text.replace("\n", "\r\n")
        with open(os.path.join(ROOT, name), "w", encoding="utf-8", newline="") as f:
            f.write(text)
    print(f"{len(patches)} patches in {len(texts)} files")


if __name__ == "__main__":
    main()
