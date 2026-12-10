# AGENTS.md
**skills** — personal agent skills collection. Languages: Markdown, JavaScript (grill-ui). Frameworks: none. Package manager(s): none.

## Commands

Build:
- None yet — add when the build system is set up

Test:
- `bash scripts/test-check-skills.sh && bash scripts/check-skills.sh`
- `bash scripts/test-guard-git.sh` (when `.claude/hooks/guard-git.sh` changes; not run by CI)
- `node tools/grill-ui/smoke.mjs` (Node 20+; when `skills/grill-ui/` or `tools/grill-ui/` changes)

Preflight (final gate): None — run Build and Test commands as the gate
Fast verify (also run by the Stop hook): `bash scripts/test-check-skills.sh && bash scripts/check-skills.sh`

## Repository

- Key directories:
  - `skills/` — one folder per skill: `skills/<name>/SKILL.md`
  - `tools/<name>/` — a skill's tests and maintenance scripts, not installed on hosts
  - `skills/grill-ui/ui/` — vendored upstream copy; change it through `tools/grill-ui/apply-overlay.mjs`
- Architecture: vexos-nix installs every `skills/<name>/` here through its `skills` flake input (`modules/agent-skills.nix`), on hosts with the ai or development feature; its other skills live in its own `files/agent-skills/`
- Constraints:
  - Skill layout: the frontmatter `name:` matches the folder name; a folder without a `SKILL.md` is not a skill
  - Skill names: a name also in vexos-nix `files/agent-skills/` or in the vexos-ai skills fails its build; check before adding a name
  - Rollout: a change here reaches a host after `nix flake update skills` in vexos-nix and a rebuild; the installed copy under `~/.claude/skills` is read-only, so edit `skills/` here
  - CI: `.github/workflows/check.yml` runs the skill checks and the grill-ui smoke test on every pull request and push to main, not the git guard test
  - Git guard: its source is the prompt in the `instructions` repo, so change it there too

## Forbidden commands

Never run these. Settings block them where possible.

None identified

## How to work

State the task's tier in one line before starting. If it fits two, use the larger.

- **Tier 1 — ask or explore** (questions, reading code, anything that changes no files): just answer.
- **Tier 2 — standard change** (bug fix, small feature, config or docs change, tests; a few files, no new dependency, no change to a public interface, schema, or build/CI config).
- **Tier 3 — major change** (new dependency; many files or modules; public interface, schema, or migration; security-sensitive code; build, CI, or deploy config; hard to reverse): plan mode, and **wait for approval** before editing.

For Tier 2 and 3, and whenever a workflow skill runs, load the `land` skill before the first edit: it holds the steps, the git and GitHub rules, review, merging, and commit text. If it is not installed, say so and stop at an open pull request. The user can ask for more or less process ("just do it", "full process"); forbidden commands, verification, review, and the merge rules still apply.

The git guard hook is for accidents: add no rules or parsing to it for contrived bypasses.

Merge policy: ask before merging, then merge when the `land` skill's merge rules hold. To make a human click merge instead, change this line to "Merge policy: stop at an open pull request."

## Agent skills

### Issue tracker

GitHub Issues on `VictoryTek/skills`, via `gh`. See `docs/agents/issue-tracker.md`.

### Triage labels

Default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context. See `docs/agents/domain.md`.
