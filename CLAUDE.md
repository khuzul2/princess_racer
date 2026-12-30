# CLAUDE.md: how Claude works in this repository

This game is built mainly by Antigravity. Claude is a second contributor and must not get in its way.
These rules cover how the two share the repository. For how to build the game, follow `AGENTS.md`, which applies to Claude too. This file does not change it.

## GitHub can be behind the real project

Antigravity works directly on `main` in the owner's local folder and commits in large, infrequent batches. Days of work can exist there before any of it reaches GitHub.

Before starting a task:
1. Run `git fetch origin main` and start the branch from `origin/main`.
2. Find out what Antigravity has changed locally but not pushed. Look at the owner's local folder if you have read access. If you do not, ask.
3. If the task needs a file with unpushed changes, or code that is not on GitHub yet, wait for a push. Do not rebuild or guess at the missing version.

## Where Claude works

- Work in a separate clone, on a `claude/<topic>` branch. Never commit or push to `main`.
- Treat the owner's local folder as read-only. Do not edit files, run git, or run Godot or Blender there. Even opening the project rewrites `.godot/` and `*.import` files.
- Deliver through a small pull request with one topic. The owner decides when it merges.
- Never force-push or rewrite a branch that Claude did not create.

## Which models Claude uses

When Claude does the building, these choices apply in place of the Gemini director and workhorse roles named in `AGENTS.md` and `.agents/`.

| Role | Model and effort |
| :--- | :--- |
| Coordination | Claude Opus, high effort |
| Workhorse tasks | Claude Sonnet |
| All modeling and graphics | Claude Opus, max effort |
| Audits of Claude's work | Claude Opus 5.6, max effort |

Modeling and graphics go to Opus at max effort even when the task is otherwise routine. Audits of Antigravity's work are Gemini Neon X-high, as `AGENTS.md` says.

## Files to leave alone unless the owner asks for that change

- Antigravity's setup: `AGENTS.md` and `.agents/`.
- Planning documents: `implementation-plan.md`, `architecture.md`, `game-design.md`, `storyboard.md` and `docs/`.
- Binary files (`.glb`, `.blend`, `.vrm`, `.png`). Git cannot merge them, so one side's work would be lost.
- Generated files: `.tres` files in `data/`, card images in `scenes/ui/art/cards/`, `assets/mounts/rider_envelopes/`, `*.import` and `*.uid`. Do not commit changes that only come from a re-import. A new script's own `.uid` file does belong in the commit.
- `project.godot` and `export_presets.cfg`, except for a line that the task needs.

The largest scripts, such as `character_creator.gd`, `princess_character.gd`, `mount_character.gd` and `anime_toon_uber.gdshader`, change in almost every batch. Prefer a new file with a small hook over edits spread through them, and never reformat them.

## Checks

The project targets Godot 4.7 stable and Blender 5.3. A fresh clone has no `.godot/` cache, so import first:

```
godot --headless --import
godot --headless --quit
godot --headless --script res://tools/<name>.gd
```

The first import of a fresh clone can crash inside Godot (signal 11). Run it again, and check that it exits with 0 before running anything else.

The validators are `headless_*.gd` and `verify_shaders.gd` in `tools/`. Some can already fail on `main`. Run them on `main` first and compare, so that an existing failure is not blamed on the change or hidden by it.

Run the checks in `tools/` that cover the change. The scripts that render images need a Vulkan GPU, so do not claim a visual check that was not run. The human approval gates in `AGENTS.md` apply to Claude's work too.

State in the pull request which checks ran and which could not.
