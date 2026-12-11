# Rex + herdr (herdr-board)

Rex is the multiplexer; herdr is the AI-agent workspace that runs inside a Rex
session. Panes you create in herdr are owned by the Rex server process on the
server machine, so they keep running after you detach and are visible from any
client that attaches later.

## Setup (already in nixflakes)

- `modules/core/tools/llm-agents/default.nix` installs `herdr`, `opencode`,
  and (via flake inputs) `rex` system-wide on every host, so they are on PATH
  in any Rex session — no per-session config needed.
- The same module's home-manager activation hook installs the `herdr-board`
  plugin at the flake-pinned rev (`herdr plugin list` to check). It also
  installs herdr's OpenCode integration for state reporting.
- No Rex `init.lua` is required: Rex sessions are persistent by design and
  herdr panes live inside them server-side.

## Start the server (endwell-server)

    nixos-rebuild switch --flake .#endwell-server   # once, on the server

The rex NixOS module (`services.rex.enable`) runs the server on
`/run/rex/server.sock`.

## Attach from a desktop

- CLI: `rex -S ssh://endwell-server` (or `rex -S <label>` after
  `rex hosts add label ssh://endwell-server`).
- rex-rune: point it at the same endpoint with `--endpoint ssh://endwell-server`.

## Use herdr inside the session

    herdr            # open the herdr workspace in the Rex session
    board tui        # herdr-board kanban CLI (~/.local/bin/board)
    herdr api snapshot   # inspect live panes / agent state

Open the board as a herdr overlay pane via the `open-board` plugin action.
Because the Rex server owns every pane, detaching from the desktop, switching
to rex-rune, or rebooting your laptop never kills a running agent — reattach
and everything is still there.
