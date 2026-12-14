# herdr-board operational addendum

Upstream skill text covers the `board` CLI only. This repo adds three
home-manager-managed tools; use them as documented in the runbook.

- Runbook: `~/.config/opencode/herdr-board-orchestration.md` — poll loop,
  space/agent policy, naming, escalation, branch/worktree policy. Read it
  before acting on the board.
- Poller: `~/.local/bin/kanban-poll [--dry-run] [--verbose]` — one shot:
  auto-finish, retry/escalate, agent naming, agent presence rescue/close.
- Watcher: `~/.config/opencode/kanban-watch [--interval 30] [--once]` —
  reports card/agent transitions and delivers progress to the main kanban
  orchestrator every cycle (default 30s).
