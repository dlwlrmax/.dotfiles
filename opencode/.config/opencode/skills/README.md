# OpenCode skills — what lives here, what does not

## In this repo (synced)

- **Custom skills** (13): `context7`, `estudy-backend`, `figma-mcp`,
  `poe-build-profile`, `poe-gear-finder`, `sql-langmaster`, `sql-web`,
  `task-management` — authored/curated; plus ECC workflow skills
  `coding-standards`, `security-review`, `strategic-compact`, `tdd-workflow`,
  `verification-loop` (MIT, see `ECC-LICENSE.txt`) — symlinked into
  `~/.config/opencode/skills/` by stow.
- **Category pointer skills** (75): `*-category-pointer` etc. — tiny
  (~516K total), each points at one category of the vault below.

## NOT in this repo (by policy)

- `~/.config/opencode/skill-libraries/` — **66MB / 1451 skills**, the
  "hidden vault" the pointers reference. Third-party regenerable content
  (Trail of Bits skills, opencode-power-pack, and similar public packs,
  imported 2026-05-19). Committing it would bloat every clone.

## Re-importing the vault on a new machine

Pointers without the vault are inert (they only list what the vault
contains). Restore the categories you actually use:

```sh
# Trail of Bits security/audit skills (example)
npx skills add trailofbits/skills --skill agentic-actions-auditor -a opencode

# waybarrios/opencode-power-pack (55 skills, OpenCode 2.0 compatible)
npx @waybarrios/opencode-power-pack install <skill>
```

Or rsync the whole vault from the original machine:

```sh
rsync -a old-machine:~/.config/opencode/skill-libraries/ \
          ~/.config/opencode/skill-libraries/
```
