#!/usr/bin/env bash
# Puts Parvaz's look over the upstream tree before a build: the icons (tool/parvaz/icons.py),
# the app's name in the translations (rename.py) and the changes to upstream files (patches.py).
# Every CI job runs it right after the checkout, so the upstream files stay as they are in git
# and a merge from upstream keeps working.
set -euo pipefail
cd "$(dirname "$0")/../.."

PY="$(command -v python3 || command -v python)"
if ! "$PY" -c 'import PIL' 2>/dev/null; then
  "$PY" -m pip install --quiet pillow 2>/dev/null || "$PY" -m pip install --quiet --break-system-packages pillow
fi

"$PY" tool/parvaz/icons.py
"$PY" tool/parvaz/rename.py
"$PY" tool/parvaz/patches.py
