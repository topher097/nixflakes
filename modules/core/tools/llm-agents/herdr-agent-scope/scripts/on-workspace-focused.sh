#!/usr/bin/env bash
# workspace.focused hook: re-scope the Agents panel to the focused workspace's repo.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

cwd=$(python3 - "$dir" <<'PY'
import sys

sys.path.insert(0, sys.argv[1])
import lib

print(lib.context_cwd() or "")
PY
)

if [ -z "$cwd" ]; then
  echo "agentscope: workspace.focused context has no workspace_cwd; leaving view unchanged" >&2
  exit 0
fi

exec bash "$dir/apply-scope.sh" "$cwd"
