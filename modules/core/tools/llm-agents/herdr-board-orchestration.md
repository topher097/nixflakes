# herdr-board orchestration runbook

How the kanban agent polls herdr-board and acts. Full CLI surface: `board skill`.

## Poll loop

```bash
board card list --json          # all active cards (skip --column to see everything)
board column list --json        # column ids, names, triggers (auto = dispatches on entry)
board card show <ID> --json     # comments + run history for triage
```

Classify each card: `idle` in a manual column → candidate for dispatch;
`running`/`awaiting` → observe, do not touch (only `awaiting` may be confirmed
via `board card run confirm <ID>`); `failed` → re-dispatch rule below; `done`
→ ignore.

## Poller script

`kanban-poll [--dry-run] [--verbose] [--state-file PATH]` runs one poll cycle
and automates the mechanical part of the loop above:

- **Auto-finish**: `idle` card, latest run outcome `ok`, and validation evidence
  (`exit 0` / `validated` / `nix-store -qR`) in a comment → comment
  `auto-finished: …` and move to `Done` (operator-authorized: bypasses the
  Review column by design — do not re-flag).
- **Failures**: first fail → `board card run retry`; second fail → move to
  `Todo` + `failed twice; needs human` comment. A state file
  (`~/.local/share/kanban-poll/state.json`) stops it re-retrying the same failed
  run across cycles. Cards with a `blocked:` comment are never dispatched.
- **Naming**: renames each card agent (matched by `card-<id>` name prefix or
  its recorded session id) when the agent name drifted from the card title's
  herdr slug.
- **Presence**: see "Agent presence policy" below — rescues missing card agents
  and closes agents of archived cards.

Cards with an open run (`running`/`awaiting`) or already in `Done` are never
touched; the orchestrator's own session is skipped. `--dry-run` prints what it
would do and writes nothing. The summary line ends with `R rescues, C closes`.

The kanban agent may call it for periodic polls instead of hand-classifying.
Judgment calls stay manual: matching a re-reported issue to a card and creating
new tickets still follow the sections below.

## Watcher script

`~/.config/opencode/kanban-watch [--interval SECONDS] [--once] [--json]
[--quiet] [--notify-agent NAME] [--state-file PATH]` is a board watcher any
monitoring agent can call. Unlike the poller it is fully dynamic: every cycle it snapshots the
board (`board card list --visibility all --json`, `board column list --json`,
`herdr agent list`), diffs it against the previous snapshot
(`~/.local/share/kanban-watch/state.json`), and prints one line per
TRANSITION:

- `created card <id>: <title>` / `archived card <id>`
- `moved card <id>: <old column> -> <new column>` (Todo → In Progress → …)
- `status card <id>: <old> -> <new>` (idle/running/awaiting/failed)
- `outcome card <id>: run <n> -> <outcome>`
- `agent up: <name> (session <id>…)` / `agent down: …` (herdr agent panes,
  keyed by session id)

Steady state prints nothing but the summary line
(`watch: N cards, T transitions, <elapsed>s`). First-ever run treats
everything as new (that is the baseline) unless `--quiet`. `--once` does a
single cycle; the default is a continuous loop re-checking every
`--interval` seconds (30). `--json` emits transitions as JSON lines. New and
archived cards are picked up automatically each cycle — no card lists are
ever configured, so there are zero hardcoded card ids.

After any cycle with transitions it delivers a one-line progress summary to
the main kanban orchestrator agent (`--notify-agent NAME`, default
`kanban-orchestrator`) via `herdr agent prompt` (targeted by pane id, never
focused, no `--wait`; skipped when the target is not live or is the watcher's
own session).

After reporting, it invokes `kanban-poll` (exit status inherited) so ALL
acting rules stay in one place: the watcher only observes, reports and
triggers — it never mutates the board itself.

## Matching a new issue to an existing ticket

1. `board card list --json` and compare title + description scope against the new issue.
2. Match found: `env -u BOARD_RUN_ID board card comment add <ID> "same issue
   re-reported: <one-line delta>"`, then re-dispatch the existing card (`board
   card run retry <ID>` if idle/failed; just move it into an auto column
   otherwise). Do NOT create a second card. The `env -u` is required: a
   dispatched agent's run id may only comment on its own card (verified —
   otherwise boardd errors 3 "agent run N does not belong to comment card").
3. No match: create a ticket (below).

## Creating a ticket

```bash
board card create --title "Short imperative title" \
  -d "What is wrong, where, and what done looks like." \
  --harness opencode --effort medium \
  --space-kind workspace --space-ref "$HERDR_WORKSPACE_ID" \
  --space-cwd "$PWD"
board card move <CARD_ID> "In Progress"    # auto column: dispatches a run on entry
```

The card's pane lands as a new tab in the CURRENT workspace (the one the
kanban orchestrator is viewing), so its agent shows up in the space-scoped
Agents panel automatically. Cards sharing one workspace are dispatched
SERIALLY by herdr-board (per-space FIFO) — that is intended for the
one-space-per-repo workflow; cards that must run in parallel get their own
space instead. Leaving it in `Todo` files it without dispatching. The card
agent's own work never uses `board move`/`cancel`/`retry` on the card it is
running in — `board done` applies the column transition.

**After dispatch**, run `kanban-poll` once (or let the next poll cycle do
it): the board labels the new tab/agent `card-<id>-<status>` and
`card-<id> <branch-slug>` at spawn — provisional only. The poller enforces
the real scheme: tab + pane label `card <id>`, agent name = slug of the
card title.

## Moving cards between columns

```bash
board card move <ID> <COLUMN>      # column name (case-insensitive) or id
```

Columns here: `Todo` (manual intake), `In Progress` (auto, on-success → Review,
on-fail → Todo), `Review` (manual), `Done`. Movement into `In Progress` is the only
way to start a run from outside; never move a card with an open run.

## Escalation rules

- Max **one** re-dispatch per ticket on fail: first fail → `board card run retry <ID>`.
- Second fail → stop; `board card move <ID> Todo` and comment
  `env -u BOARD_RUN_ID board card comment add <ID> "failed twice; needs human"`
  so a person picks it up.
- A blocked ticket gets a comment, not an agent:
  `env -u BOARD_RUN_ID board card comment add <ID> "blocked: <what it is waiting on>"`.
- Your own card reports via `board comment "..."` + `board done --outcome ok|fail`
  (no card id; defaults to `$BOARD_CARD_ID`).

## Agent presence policy

Invariant: **every non-archived card has its agent visible in `herdr agent
list`, and every archived card's agent is absent.** Card panes die on their own
(spawn failures, tab/pane closes) while the opencode session survives forever
in opencode's DB, so a missing pane is not a lost card run — it is a presence
drift.

- **Rescue** a non-archived card whose recorded run session has no live agent
  pane: `board card run focus <CARD_ID> <RUN_ID>` (the run id comes from
  `card show --json` `runs[]`). The board resumes the recorded harness
  conversation in a new pane in the card's tab; it never re-sends the task and
  creates no run row (ephemeral pane, no `$BOARD_RUN_ID`). Read the returned
  `action`: `focused_recorded_pane` / `focused_rescued_pane` / `rescued`. If
  focus refuses (no recorded conversation id, resume unsupported), report the
  reason and leave it — do NOT force with retry.
- **Close** the pane of an archived card's session: `herdr pane close <PANE_ID>`
  (idempotent). Never close a pane whose session is the orchestrator's
  (`$OPENCODE_SESSION_ID`) or a non-card agent.
- Never rescue a card with an open run (`running`/`awaiting`, or a run with no
  `ended_at`); use the escalation rules instead. One rescue per card per poll
  cycle: the poller records `rescued_run` in its state file and does not retry
  the same run until the card's state changes (a new run id).
- `kanban-poll` enforces this every cycle (after classify/retry/naming);
  `--dry-run` prints `rescue card …: would run focus run …` /
  `close card …: would close pane …` and mutates nothing.

## Branch and worktree policy

Research-backed (Claude Code worktrees docs, Graphite stacked-PRs, Anthropic
multi-agent post; see session 2026-12-10): sharing one worktree across parallel
lanes is the documented failure mode (index.lock races, checkout clobbers,
pane-binding errors from stray panes — card 1's `spawn failed: w4:pN not
found`). herdr-board serializes same-workspace cards anyway, so a shared
worktree buys nothing but that queueing.

- **Default: cards work in the orchestrator's current branch.** No per-card
  branch, no worktree unless the work needs isolation. Worktree spawned ONLY
  when: the card rebuilds heavily while other lanes run, parallel cards edit
  the same files, or the operator's brief says so. Completed worktree cards
  merge into the overarching branch once their card hits Done.
- **Hanging-issue fixes = new cards working in the overarching branch** (not
  branches off branches). After review finds hanging issues, file fresh cards;
  they fix directly on the overarching branch; main merges happen via PR
  after review.
- **Stacked branches stay for the rare parallel-isolated case only** (two
  genuinely isolated lanes that must build on each other): child dispatches
  only after the parent hits Done, child branch based on parent branch head.
- **Isolation is the agent's job, not the board's.** `new-workspace` is a herdr
  pane container, NOT a git worktree — no checkout happens. When a card needs
  its own checkout, the agent runs `herdr worktree create --branch <slug>`
  itself; its brief must say so.
- **Serialized same-diff pairs:** implementer + reviewer or a fix extending
  another card's diff (card 4 extending card 5) may deliberately share a
  worktree, because they run serialized by design.
- **Integration branch merges one at a time.** Worktree branches merge into
  `integrate/<topic>` individually, with a build run between merges. Only the
  integration branch merges to main — via PR, after the Review gate.
- Nix note: eval checks are cheap in any checkout; only rebuild-running cards
  justify a separate worktree.

## Session roles: orchestrator vs card runs

Two kinds of opencode sessions live in herdr's agents list:

- **Orchestrator** — the top-level session driving the board. It is **not a
  card**: it gets no board row, no runs, and must never create, comment on, or
  move a card "for itself". It may still carry a stale `$BOARD_CARD_ID` /
  `$BOARD_RUN_ID` when its pane was born from a card's workspace (observed:
  the orchestrator inheriting card 4's env) — ignore those variables; they
  describe the pane's origin, not this session's role. Name the session
  explicitly (e.g. "Kanban Orchestrator (not a card)") so it reads as a role,
  not a card.
- **Card runs** — dispatched by the board into `card-<id>` herdr tabs, with
  fresh `$BOARD_CARD_ID` + `$BOARD_RUN_ID` for their own card. They report via
  `board comment` + `board done` and never touch other cards.

Identification rule: a real card session = `card-<id>` tab + matching
`$BOARD_CARD_ID` + an open run on that card. Anything else in the agents list
is not board work.

## Naming convention (enforced by the kanban agent)

herdr surfaces: opencode session title (`OC | <title>`), workspace label,
tab label, pane label, agent `name` (agents panel; lowercase slug, 1–32
chars, globally unique), and the board card itself. All card surfaces must
reflect the card's current state — the board sets `card-<id>-in-progress`
once at dispatch and never updates it (observed: card-2 stuck at
"in-progress" after landing in Review).

| Surface | Orchestrator | Card |
| --- | --- | --- |
| opencode session title | "Kanban Orchestrator (not a card)" | "Card <id>: <short description>" |
| workspace label | "Kanban Orchestrator" (+ "(not a card)" for pane-origin workspaces) | — (cards MUST live in the orchestrator's workspace) |
| tab + pane label | same as workspace | `card <id>` |
| agent `name` | `kanban-orchestrator` / `orchestrator-not-a-card` | slug of the card title (<=32 chars) |

Cards: the tab and pane label carry only `card <id>`; the AGENT name (left
panel) carries the work description as a lowercase herdr slug (spaces → `-`,
truncated to 32; collision falls back to `card-<id>-<state>`, then skips).
The kanban poller renames on every state change and relabels drifted tabs.

The orchestrator's workspace label is reserved: no card may be dispatched
into a workspace labelled "Kanban Orchestrator", and the kanban agent
renames back any workspace that drifts.

## Orchestrator workspace layout

The orchestrator workspace ("Kanban Orchestrator") has two tabs:

1. **Kanban Orchestrator** — the orchestrator's opencode session.
2. **herdr board** — a pane running `board tui` (the kanban board TUI), so
   board state is one tab away. Ensure it exists on every orchestrator
   session start: `herdr tab create --workspace <wid> --label "herdr board"`
   (skip if a tab with that label exists), then run `board tui` in its root
   pane. `agent_status: unknown` on that pane is normal — it is a plain
   process, not a detected agent. (Live instance: workspace w4, tab w4:t2.)

## Agent panel scoping (herdr-space-scoped-agents plugin)

Upstream plugin (github:ShankyJS/herdr-space-scoped-agents, installed from
the herdr.dev catalog): scopes the Agents panel to the CURRENT space via the
`current_workspace_id` agent-view context — switch spaces and the panel
follows. Only the panel and agent-keybind order change; notifications and
the `agent list` API stay global (kanban-poll and the kanban agent see every
card's agent).

- Modes persist across restarts (plugin state dir): `current` (scoped,
  default) or `all`. Switch: `herdr plugin action invoke current|all|toggle
  --plugin herdr-space-scoped-agents`; the `workspace.focused` hook re-asserts
  the mode on every switch, which also restores it after a server restart on
  first focus.
- The native `ui.agent_panel_scope` setting remains retired upstream; this
  plugin is the supported replacement. Update = uninstall + reinstall.
- Cards therefore MUST be created into the current workspace (see
  "Creating a ticket": `--space-kind workspace --space-ref
  $HERDR_WORKSPACE_ID`), so card agents appear in the repo's space.

## Spaces and agents layout

One space per kanban board session, created by `just kanban-space` (workspace
"Kanban Orchestrator" + opencode orchestrator agent + board tui tab). All
cards are created `--space-kind workspace --space-ref <that workspace id>` so
dispatched card agents appear as tabs/agents in THAT space — the space-scoped
agents panel then lists orchestrator + all card agents together.

`new_workspace` cards (observed on cards 5-8: lanes 1-4, one agent per space)
are the failure mode this replaces; only for operator-requested isolated
lanes. The plugin honors both kinds
(herdr-board crates/board-daemon/src/dispatch/space.rs): `workspace` resolves
by id/label and creates nothing; `new_workspace` creates (or reuses by label)
a workspace at dispatch time.

## Gaps

herdr-board is forked at github:topher097/herdr-board (branch
fix/opencode-2-5-argv) for opencode 2.5.0 argv compat; `just
herdr-plugin-update` follows the flake pin.

No non-interactive way to set a herdr session at creation beyond `card create
--session`; the daemon default is otherwise used. Delete needs `--yes` in
scripts and an idle/terminal card (cancel an open run first).
