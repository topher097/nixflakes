#!/usr/bin/env bash
# Tag every pane with repo=<git root of its cwd> (source agentscope).
# Idempotent: skips panes whose token is already current. Startup hook.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

exec python3 - "$dir" <<'PY'
import sys

sys.path.insert(0, sys.argv[1])
import lib

tagged = skipped = failed = 0
for pane in lib.snapshot().get("panes", []):
    cwd = pane.get("cwd")
    if not cwd:
        continue
    root = lib.git_root(cwd)
    if (pane.get("tokens") or {}).get("repo") == root:
        skipped += 1
        continue
    try:
        lib.report_repo(pane["pane_id"], root)
        tagged += 1
    except Exception as err:  # pane may close mid-scan
        failed += 1
        print(f"agentscope: tag {pane['pane_id']} failed: {err}", file=sys.stderr)

print(f"agentscope: tagged {tagged} pane(s), {skipped} already current, {failed} failed")
PY
