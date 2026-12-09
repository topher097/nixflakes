# Orchestrator workflow rules

- **Implementation plans**: plans live in `.plans/` as markdown, short
  kebab-case names reflecting content, structured with subagent lanes in
  mind (one section per lane, its scope and validation owner) and written
  to track step progress. After writing, overview the plan with the
  `verification-planning` skill and apply its updates before delegating work.
- **Subagent code edits**: every code-touching subagent gets the `ponytail`
  skill named explicitly in the delegation brief — never as an implied
  default.
- **Lane review (subagents)**: run the `ponytail-review` skill on each
  subagent lane's output before reconciling; send fixes back through the
  same lane.
- **Final review (sessions)**: run the `caveman-review` skill on the finished
  overall implementation before declaring done.
- **Pre-commit skip**: run pre-commit hooks only when the commit touches
  files the hooks cover. Pure non-code commits (docs, generated files) skip
  pre-commit. Always run it before pushing or opening a PR.
- **Codemap updates**: before every commit, update `codemap.md` (root) and
  the touched folder's `codemap.md` when the changes affect architecture,
  directories, module responsibilities or data flow. Skip for trivial diffs
  that change none of these — and skip entirely when the repo has no
  `codemap.md`.
