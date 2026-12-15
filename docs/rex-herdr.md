# Rex + herdr

Rex is the multiplexer; herdr is the AI-agent workspace that runs inside a Rex
session. Panes you create in herdr are owned by the Rex server process on the
server machine, so they keep running after you detach and are visible from any
client that attaches later.

## Setup (already in nixflakes)

- `modules/core/tools/llm-agents/default.nix` installs `herdr`, `opencode`,
  and (via flake inputs) `rex` system-wide on every host, so they are on PATH
  in any Rex session — no per-session config needed.
- herdr-board and herdr's OpenCode integration are **disabled** (the
  activation hooks were removed from `default.nix`); orchestration now runs
  through the integration-plan markdown files in `docs/plans/` instead of a
  kanban board.
- oh-my-opencode-slim multiplexer integration is enabled with `type: "auto"`
  (`oh-my-opencode-slim.json`): when opencode runs inside a Rex terminal
  (`REX_SESSION`/`REX_BLOCK` set, `rex` on PATH), every subagent session gets
  its own split pane anchored next to the parent, running
  `opencode mini --session <id>`. Panes close on stable idle or deletion and
  are rebuilt when the child turns busy again. Layout follows
  `multiplexer.layout` (`main-vertical` default → right split; each split uses
  `100 - main_pane_size` percent). Logs:
  `$HOME/.local/share/opencode/log/oh-my-opencode-slim.tui-*.log`.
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

    herdr                # open the herdr workspace in the Rex session
    herdr api snapshot   # inspect live panes / agent state

Because the Rex server owns every pane, detaching from the desktop, switching
to rex-rune, or rebooting your laptop never kills a running agent — reattach
and everything is still there.

## Multiplexer notes (Rex adapter)

- Detection order is cmux-tui → tmux → Zellij → Herdr → Rex → kitty →
  WezTerm → Orca, so a nested tmux/Zellij session inside Rex wins; run
  opencode directly in a plain Rex block for the Rex adapter to engage.
- No spawn-time env injection: v2 remote viewers with a password and v1
  viewers with `OPENCODE_SERVER_PASSWORD` fail closed (shared-service
  viewers need no secret transport).
- No crash-leftover sweep for Rex: close leftover child blocks manually if
  the client dies mid-run.
- Filter which subagents get panes with `multiplexer.agents` in
  `oh-my-opencode-slim.json`; a filtered agent still runs, only its pane is
  skipped.
