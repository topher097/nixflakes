# Integration plan: disable herdr opencode/herdr-board, enable oh-my-opencode-slim multiplexer (auto)

Branch: `slim-multiplexer-auto`. Rex is the multiplexer going forward; oh-my-opencode-slim
opens subagent panes (type `auto`, detects Rex via `REX_SESSION`/`REX_BLOCK`). Kanban is
replaced by these integration-plan markdown files with progression tracking.

## Progress

- [x] Scope recon (herdr references, slim config, justfile recipes)
- [x] Branch created
- [x] flake.nix: drop `herdr-board` input
- [x] default.nix: remove `installHerdrOpencodeIntegration` + `installHerdrBoard` hooks,
      herdr-board home.file entries, `herdrBoardRev`
- [x] oh-my-opencode-slim.json: add `multiplexer.type = "auto"`, disable `kanban` agent
      (`disabled_agents`), drop kanban overrides/preset entries
- [x] Delete herdr-board artifacts (vendored skill dir, runbook, kanban-poll, kanban-watch)
- [x] justfile: strip board from herdr-release-update / herdr-plugin-update / update,
      drop `herdr-board`, `kanban-space`, `board-clear` recipes
- [x] docs/rex-herdr.md: reflect no-board, no-opencode-integration, slim multiplexer
- [x] flake.lock refreshed (`nix flake lock`)
- [x] Validation: nix eval of host config + JSON parse

## Follow-up (2026-12-15): remove herdr from the config

The herdr adapter kept winning multiplexer detection (`auto` checks herdr
before Rex) and pane creation failed (`admission-unavailable`), so herdr is
pulled entirely for now:

- [x] flake.nix: drop `herdr` input
- [x] default.nix: drop `herdrPackage` from systemPackages
- [x] justfile: drop `herdr-release-update`, `herdr-plugin-update`, the
      update-target deps and the herdr PATH warning
- [x] docs/rex-herdr.md → docs/rex-opencode.md (herdr removed from the story)
- [x] flake.lock refreshed; eval + `just --summary` validation
- [ ] Manual on running machines: `herdr plugin uninstall herdr-board`,
      `herdr integration uninstall opencode`; herdr leaves PATH at the
      next rebuild
