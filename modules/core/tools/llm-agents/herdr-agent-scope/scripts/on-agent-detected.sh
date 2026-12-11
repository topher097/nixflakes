#!/usr/bin/env bash
# pane.agent_detected hook: tag the new pane's repo so it shows in its repo space.
# Missing data is fine — the next startup tag-all catches up.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

exec python3 - "$dir" <<'PY'
import json
import os
import sys

sys.path.insert(0, sys.argv[1])
import lib

try:
    event = json.loads(os.environ.get("HERDR_PLUGIN_EVENT_JSON") or "{}")
except ValueError:
    event = {}
data = event.get("data") or {}
pane_id = data.get("pane_id") or event.get("pane_id")
if not pane_id:
    print("agentscope: agent_detected event has no pane_id; skipping", file=sys.stderr)
    sys.exit(0)

try:
    pane = next(p for p in lib.snapshot().get("panes", []) if p.get("pane_id") == pane_id)
except Exception as err:  # no such pane yet, or snapshot unavailable
    print(f"agentscope: cannot tag {pane_id}: {err}; startup tag-all will catch up", file=sys.stderr)
    sys.exit(0)

cwd = pane.get("cwd")
if not cwd:
    print(f"agentscope: {pane_id} has no cwd; startup tag-all will catch up", file=sys.stderr)
    sys.exit(0)

root = lib.git_root(cwd)
try:
    lib.report_repo(pane_id, root)
    print(f"agentscope: tagged {pane_id} repo={root}")
except Exception as err:  # pane may have closed already
    print(f"agentscope: tag {pane_id} failed: {err}", file=sys.stderr)
PY
