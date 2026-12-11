#!/usr/bin/env bash
# Point the Agents panel at one repo: agents whose pane carries repo=<root>.
# $1 = repo path (default: focused workspace cwd). No panes are touched.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

exec python3 - "$dir" "$@" <<'PY'
import os
import sys

sys.path.insert(0, sys.argv[1])
import lib

target = (sys.argv[2] if len(sys.argv) > 2 else "") or lib.context_cwd()
if not target:
    target = lib.focused_workspace_cwd(lib.snapshot())
if not target:
    print("agentscope: no repo cwd to scope to; leaving view unchanged", file=sys.stderr)
    sys.exit(0)

root = lib.git_root(os.path.abspath(os.path.expanduser(target)))
reply = lib.set_repo_view(root)
ok = reply.get("result", {}).get("active") is True
print(f"agentscope view: repo={root}", "active" if ok else f"unexpected reply: {reply!r}")
sys.exit(0 if ok else 1)
PY
