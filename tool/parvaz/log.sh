#!/usr/bin/env bash
# Runs a command with its output also kept in $RUNNER_TEMP/logs/<name>.log; the report job of
# .github/workflows/parvaz.yml publishes those logs on the ci-logs branch.
#   bash tool/parvaz/log.sh <name> <command> [args...]
set -uo pipefail
name="$1"
shift
dir="${RUNNER_TEMP:-/tmp}/logs"
mkdir -p "$dir"
echo "\$ $*" >> "$dir/$name.log"
"$@" 2>&1 | tee -a "$dir/$name.log"
status=${PIPESTATUS[0]}
echo "exit $status" >> "$dir/$name.log"
exit "$status"
