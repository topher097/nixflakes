#!/usr/bin/env bash
# Re-apply the workspace-scoped agent view (plugin [[startup]] hook).
# Dynamic filter: agents of the workspace being presented right now.
# No panes are created or touched; this only changes the Agents panel view.
set -euo pipefail

sp=${HERDR_SOCKET_PATH:-$HOME/.config/herdr/herdr.sock}
python3 - "$sp" <<'PY'
import json, os, socket, sys
sp = sys.argv[1]
req = {"id": "agentscope-startup", "method": "agent.view.set", "params": {
    "source": "plugin:agentscope", "label": "current-workspace-agents",
    "filter": {"op": "eq", "field": "workspace_id",
               "value": {"context": "current_workspace_id"}}}}
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(8)
s.connect(sp)
s.sendall((json.dumps(req) + "\n").encode())
buf = b""
while True:
    try:
        chunk = s.recv(65536)
    except socket.timeout:
        break
    if not chunk:
        break
    buf += chunk
    if b'"agentscope-startup"' in buf:
        break
reply = None
for line in buf.split(b"\n"):
    line = line.strip()
    if not line:
        continue
    try:
        msg = json.loads(line)
    except ValueError:
        continue
    if msg.get("id") == "agentscope-startup":
        reply = msg
        break
ok = reply is not None and reply.get("result", {}).get("active") is True
print("agentscope view:", "active" if ok else f"unexpected reply: {reply!r}")
sys.exit(0 if ok else 1)
PY
