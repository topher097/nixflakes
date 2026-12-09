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
  --harness opencode --effort medium
board card move <CARD_ID> "In Progress"    # auto column: dispatches a run on entry
```

Leaving it in `Todo` files it without dispatching. The card agent's own work never
uses `board move`/`cancel`/`retry` on the card it is running in — `board done` applies
the column transition.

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

## Gaps

No non-interactive way to set a herdr session at creation beyond `card create
--session`; the daemon default is otherwise used. Delete needs `--yes` in
scripts and an idle/terminal card (cancel an open run first).
