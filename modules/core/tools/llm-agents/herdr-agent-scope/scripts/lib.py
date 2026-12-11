"""Shared helpers for the agentscope herdr plugin (python3 stdlib only)."""

import functools
import json
import os
import socket
import subprocess

SOURCE = "agentscope"
VIEW_SOURCE = "plugin:agentscope"
VIEW_LABEL = "repo-agents"


def socket_path():
    return os.environ.get("HERDR_SOCKET_PATH") or os.path.expanduser(
        "~/.config/herdr/herdr.sock"
    )


def rpc(method, params, req_id="agentscope", timeout=8.0):
    """Send one request; scan newline-delimited replies for the matching id."""
    marker = json.dumps(req_id).encode()
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    sock.settimeout(timeout)
    buf = b""
    try:
        sock.connect(socket_path())
        sock.sendall(
            (json.dumps({"id": req_id, "method": method, "params": params}) + "\n").encode()
        )
        while True:
            try:
                chunk = sock.recv(65536)
            except socket.timeout:
                break
            if not chunk:
                break
            buf += chunk
            if marker in buf:
                break
    finally:
        sock.close()
    for line in buf.split(b"\n"):
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except ValueError:
            continue
        if msg.get("id") == req_id:
            return msg
    raise RuntimeError(f"{method}: no matching reply ({buf[:200]!r})")


def snapshot():
    return rpc("session.snapshot", {"include_screen": False})["result"]["snapshot"]


@functools.lru_cache(maxsize=None)
def git_root(path):
    """Git top-level of path; the path itself when it is not in a repo."""
    try:
        out = subprocess.run(
            ["git", "-C", path, "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            timeout=5,
        )
    except (OSError, subprocess.SubprocessError):
        return path
    if out.returncode != 0:
        return path
    return out.stdout.strip() or path


def context_cwd():
    """workspace_cwd from the plugin context, else from the event payload."""
    for var in ("HERDR_PLUGIN_CONTEXT_JSON", "HERDR_PLUGIN_EVENT_JSON"):
        try:
            data = json.loads(os.environ.get(var) or "{}")
        except ValueError:
            continue
        cwd = data.get("workspace_cwd") or (data.get("data") or {}).get("workspace_cwd")
        if cwd:
            return cwd
    return None


def focused_workspace_cwd(snap):
    """cwd of the focused workspace's active-tab focused pane (or first pane)."""
    workspace = next((w for w in snap.get("workspaces", []) if w.get("focused")), None)
    if not workspace:
        return None
    panes = [p for p in snap.get("panes", []) if p.get("workspace_id") == workspace["workspace_id"]]
    active = workspace.get("active_tab_id")
    on_tab = [p for p in panes if p.get("tab_id") == active]
    pick = [p for p in on_tab if p.get("focused")] or on_tab or panes
    return pick[0].get("cwd") if pick else None


def report_repo(pane_id, root):
    rpc(
        "pane.report_metadata",
        {"pane_id": pane_id, "source": SOURCE, "tokens": {"repo": root}},
        req_id=f"agentscope-tag-{pane_id}",
    )


def set_repo_view(root):
    """Point the plugin's Agents panel view at one repo root; reply says active."""
    return rpc(
        "agent.view.set",
        {
            "source": VIEW_SOURCE,
            "label": VIEW_LABEL,
            "filter": {"op": "eq", "field": {"token": "repo"}, "value": root},
        },
        req_id="agentscope-view",
    )
