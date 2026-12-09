# skills

My own agent skills, one folder per skill under `skills/`:

```
skills/<name>/SKILL.md   # name: in the frontmatter matches the folder
```

A folder without a `SKILL.md` is not a skill. CI runs `scripts/check-skills.sh`, which requires each `SKILL.md` to have a `name:` matching its folder and a `description:`.

| Skill | What it does |
|-------|--------------|
| [`grill-ui`](skills/grill-ui/SKILL.md) | Matt Pocock's grilling interview on a local browser page instead of in chat ([details](tools/grill-ui/README.md)) |
| [`land`](skills/land/SKILL.md) | Steps and rules for landing a Tier 2 or 3 change, from research to merged pull request |

## Install

**NixOS (vexos-nix):** automatic. vexos-nix takes this repo as the `skills` flake input, and `modules/agent-skills.nix` links every skill here into `~/.claude/skills` and `~/.agents/skills`. A change here reaches a host after vexos-nix's `flake.lock` picks it up (its daily flake update, or `nix flake update skills` in a vexos-nix checkout) and the host updates and rebuilds.

**Anywhere else:** link the skill folder into the agent's skills directory.

```bash
# Linux / macOS
ln -s "$PWD/skills/land" ~/.claude/skills/land
ln -s "$PWD/skills/land" ~/.agents/skills/land
```

```powershell
# Windows (a junction needs no admin rights)
New-Item -ItemType Junction -Path "$HOME\.claude\skills\land" -Target "$PWD\skills\land"
```

## Adding a skill

Add `skills/<name>/SKILL.md` through a pull request. vexos-nix picks it up without any change there. A name that is already in vexos-nix's `files/agent-skills/` fails the vexos-nix build, so pick a new one.
