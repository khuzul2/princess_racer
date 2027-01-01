# AGENTS.md: rules for everyone who works on Princess Combat Racer

These are the rules that every task needs. Read the other documents only when the task touches them (table in §2). `CLAUDE.md` says who does what and how work reaches `main`.

Keep this file under 12 KB: agents load it in every conversation, and Antigravity cuts off long rule files. Put details into the documents in §2, and never copy counts that a check in `tools/` already prints.

## 1. Quality bar and way of working

**This is a flagship anime game. Every first version must already have production quality:** models, textures, animation, materials, lighting, environments, effects, UI and motion. It matches or exceeds `docs/reference_art/` and the Princess Creator stage (`Royal Persona` / `Royal Stables`). There is no "greybox first, art later".

1. Read `implementation-plan.md` for the current state and the next step.
2. **New visual designs:** first study how good anime and stylized 3D games solve it. Then show the owner several concrete alternatives as pictures (concept sheets or engine renders), and build only what they chose. This covers new designs and undecided art direction. It does not cover repairs, or work towards a design the owner has already approved.
3. Build it, then run the checks that cover the change: `python tools/run_checks.py --scope <part>` (`--help` lists the parts, `all` runs everything), or `--only <name>`. The Godot and Blender commands are in `.agents/plugins/princess-studio/skills/blender-godot-pipeline/SKILL.md`.
4. Render every visual change in Vulkan Forward+ and compare it side by side with the approved reference before you call it done.

## 2. Where things live

| Path | Content |
| :--- | :--- |
| `scripts/autoloads/` | All autoload singletons. Never create `res://systems/` or other parallel folders. |
| `scripts/{character,racing,combat,ui}/`, `scenes/`, `shaders/` | Game code, scenes and shaders |
| `data/` | `.tres` resources (garments, accessories, hair, mounts, weapons) |
| `assets/characters/princess_base/` | The frozen princess: cage, `base_princess.glb`, UV masks |
| `assets/mounts/ground/`, `assets/mounts/sky/` | Ground: pony, horse, unicorn, kirin, lion. Flying: Pegasus, griffin, wyvern, alicorn, dragon. Base rigs and seeds are in `mount_base/` next to them. |
| `assets/tracks/`, `assets/weapons/`, `assets/mobs_and_obstacles/` | Track kit, weapons, targets |
| `tools/` | Checks (`headless_*.gd`, `verify_shaders.gd`) and render tools |
| `tools/blender_mcp/` | Blender Python scripts |
| `_archive_v1/` | Old documents. Do not read them. |

| Read this | When the task touches |
| :--- | :--- |
| `docs/QUALITY_GATES.md` | 3D models, animations, environments, props, roads, water; every audit |
| `docs/AI_AGENT_ASSET_GUIDE.md` | Making assets: sources, Blender steps, UV masks, `.tres` fields |
| `docs/UI_STYLE_GUIDE.md` | Menus, HUD, configurators |
| `architecture.md` | Budgets, shaders, physics, rigs, flight, autoload duties |
| `game-design.md`, `storyboard.md` | Rules of the game, characters, tracks |
| `docs/milestones_archive.md` | How a finished milestone was built |

`docs/reference_art/*.jpg` are 2–3 MB each. Open them only to judge or design visuals.

## 3. Hard rules

1. **Engine:** Godot 4.7 stable, `Forward+`, built-in Jolt Physics 3D, AgX tonemapping. Never fall back to GodotPhysics3D or the Compatibility renderer. Blender 5.3.
2. **Frame budget:** 60 FPS (16.6 ms) with 8 active racers. Triangle, bone, draw-call and physics budgets are in `architecture.md`.
3. **One shader, colors by uniform:** characters, garments and mounts use `shaders/anime_toon_uber.gdshader`. In the landscape, plants, ground, roads, stone, castles and the aqueduct get their painted materials from `scripts/racing/painted_look.gd`, and other props of the track kit use `shaders/stylized_pbr_environment.gdshader`, all without outlines. Recolor through its 3-channel palette uniforms and packed masks. Never duplicate or recolor textures.
4. **Frozen princess skeleton:** the 99 bones of `base_princess.glb`, their rest axes and `UV0` never change. No garment, hair or animation task may rename, reparent or re-pose them.
5. **Duplicate skins:** call `mesh_instance.skin = mesh_instance.skin.duplicate()` before changing bind poses for height, or all racers change together.
6. **Hair and skull seam:** hair hangs on the `Head` bone (`HairRoot`) and gets its height from there. Never put `Height_*` BlendShapes on hair. All `Face_*` BlendShapes are zero above the hairline.
7. **Models and animations need the owner's approval three times:** Gate A for the references, before modeling. Gate B for the model on video, before animating. Gate C for the animations on video. An independent audit comes before each gate. Never go from a concept straight to a finished animated model. Manes, fur and tack are separate meshes over a closed, symmetrical body. Never freeze a mount's hips to pass a clipping check. **`mount_lion` is approved and locked: do not change it without asking the owner.** Details: `docs/QUALITY_GATES.md` §1.
8. **Blender only by script:** use deterministic, version-controlled scripts in `tools/blender_mcp/`. Put a new pass in a small file of its own there instead of adding it to a large script. No interactive modeling and no untracked one-off mesh changes. Always pass `--python-exit-code 1`, or a crashed script still reports success.
9. **UI:** every screen follows `docs/UI_STYLE_GUIDE.md` (`Refined Royal Glass`, built with `royal_atelier_theme_builder.gd`), with all four states for gamepad focus. `Royal Persona` and `Royal Stables` share one shell and one source for lighting, wind and render settings, so they always look the same.
10. **No placeholders:** no props, buildings or trees made of `BoxMesh`, `CylinderMesh`, `SphereMesh` or `PrismMesh`, no flat procedural ground, no stiff stand-in animations. Details: `docs/QUALITY_GATES.md` §2.
11. **Roads, bridges, water and props** pass `tools/headless_road_and_path_audit.gd` before the owner sees them. Details: `docs/QUALITY_GATES.md` §3.
12. **Outfit and accessory tiers:** every outfit and accessory slot has 40 options: 4 base, 8 bronze, 16 silver, 8 gold and 4 platinum. This includes mount tack. Lingerie is the exception and is all base. Each item must feel like its tier, from basic but still nice (base) to flashy and awesome (platinum). Details: `game-design.md` §3.

## 4. Autoloads (`project.godot`)

`GraphicsManager`, `SaveManager`, `WardrobeDB`, `RaceDirector` and `WindManager`, each in `scripts/autoloads/` under its snake_case name.

## 5. Code

* Static typing everywhere: `var speed: float = 0.0`, `func apply_hit(dmg: float) -> void:`.
* Prefer typed signals and `.tres` resources over hardcoded dictionaries.
* Every new `.gdshader`, `.glb` and `.tres` imports headless without warnings or shader errors.
* Do not reformat files or change lines that the task does not need. The largest scripts are changed by many tasks: prefer a new file with a small hook.
* Godot rewrites `*.import` files on every import. Do not hand them in unless the task changed the asset. A new script's own `.uid` file belongs to it. `assets/mounts/rider_envelopes/` is generated and not in Git.

## 6. Project tracking

**Delegated tasks:** if your prompt starts with `DELEGATED TASK`, Claude called you and does the tracking itself. The rest of this section does not apply. Do not commit, pull, push, switch branches or edit `implementation-plan.md`. Leave your changes uncommitted and end with a report of under 40 lines: files changed, checks run with their exit codes, what you could not test, and open problems.

Claude follows `CLAUDE.md` for branches and for bringing work to `main`. A conversation that the owner starts in Antigravity does this:

1. Before a task: `git pull --no-rebase --no-edit`.
2. A task is not finished, paused or shown at a gate until `implementation-plan.md` is up to date: the status row with its date and the `[ ]` / `[~]` / `[x]` mark. Mark `[x]` only after the check passed, and name the check.
3. Resume notes (done, next step, open failures) belong in the plan, not in a private `brain/` folder.
4. Commit only the files of the task, together with the plan. One task, one commit. Unfinished work gets a `wip:` message.
5. `git pull --no-rebase --no-edit`, then `git push`. If either fails, stop and tell the owner. After a merge conflict, run `git merge --abort` first. Never force-push, rebase or stash.
6. End the report with the commit hash, whether it is pushed, and the plan lines you changed.

## 7. Roles, reviews and tokens

* **Roles, models and reviews** are in the table in `CLAUDE.md`. In short: Claude directs and builds models, animations and graphics. Gemini Neon builds code, and Neon X-high reviews it. Whoever built something never judges it alone.
* **Work that Antigravity builds without Claude** is audited by Gemini Neon X-high.
* **Auditors change nothing.** `asset-step-auditor` checks assets before every gate, `sprint-reviewer` checks code, and `milestone-auditor` runs once at the end of a milestone. Their checklists are in `.agents/plugins/princess-studio/agents/`.
* **Save tokens:** briefs under 80 lines with exact files and numbers, reports under 40 lines, no raw logs. Read the parts of a large file that you need, not the whole file.
* **Taste gates** at the end of milestones are in `docs/QUALITY_GATES.md` §4.
