# CLAUDE.md: how Claude runs this project

Claude directs this project. Gemini Neon, called through Antigravity's command line `agy`, is the main workhorse.
These rules cover who does what and how the work moves. For how to build the game, follow `AGENTS.md`, which applies to Claude too.

## Who does what

| Role | Model and effort |
| :--- | :--- |
| Coordination: planning, briefs, checking results, bringing work to `main` | Claude Opus, high effort |
| Workhorse: code, tools, tests, fixes | Gemini Neon, medium effort, through `agy` |
| Workhorse when Neon runs low | Claude Sonnet |
| All modeling, animation and graphics | Claude Opus, max effort |
| Backup for modeling and animating | Gemini Neon, xhigh effort |
| Review of every task, and second opinions | Gemini Neon, xhigh effort, in a fresh session |
| Audit of what Claude built | Claude Opus 5.6, max effort, once, after the Neon review is clean |

- Modeling, animation and graphics go to Opus at max effort even when the task is otherwise routine. When Claude's limits run low, Neon at xhigh effort takes over modeling and animating. It can also double-check a model that Opus built.
- Neon must not be the only judge of Neon's work. Claude reads every Neon diff and runs the checks itself.
- The human approval gates in `AGENTS.md` stay with the owner. No review or audit replaces them.
- Show the owner pictures and videos directly in the conversation, never as links or file paths.

## Handing a task to Neon

Neon runs on the owner's PC, in the workshop of the topic (see "Where Claude works"). Do not run it in `C:\dev\princess_racer`: a run that goes wrong must not touch the real game.

1. **Prepare the workshop once.** `git remote set-url --push origin DISABLED` stops Neon from pushing. An empty file `.git/claude-delegated` keeps the tracking hook quiet. Never put that file in the real folder.
2. **Start clean.** Create a `claude/<topic>` branch from the newest `main` of the real folder. Run one building task at a time in a workshop.
3. **Write a brief of under 80 lines.** Its first line is `DELEGATED TASK`. Name the files, the wanted behaviour and the limits. Always include: "Do not commit, pull or push, even if a hook asks for it. Never open anything under .git or .godot, or outside this folder." Such a read is refused and ends the run without a result, and nothing technical stops a local commit. Hand over whole tasks, not single questions: Google's terms forbid using Antigravity as a raw model proxy.
4. **Run it**, with standard input closed. The effort is part of the model name.
   - Build: `agy --model gemini-4-neon-medium --mode accept-edits --output-format json --print-timeout 15m -p $prompt`
   - Review: `agy --model gemini-4-neon-xhigh --mode plan --output-format json --print-timeout 15m -p $prompt`
   - Modeling needs more than 15 minutes: raise `--print-timeout`, or continue the conversation.
5. **Look for a result.** A failed or refused run still reports success and exits with 0. Judge it by its answer and its diff, and read the error output for refused permissions. An empty answer or diff is a failure. Never use `--dangerously-skip-permissions`.
6. **Check it.** Read the diff, run the checks, then have Neon review it in a fresh session. Verify each finding in the code: Neon calls everything certain, and its line numbers can be off. Send faults back once or twice. After two failed attempts, Claude finishes the task.
7. **Commit it and bring it over.** Only Claude commits. Then bring the branch to the real folder, as described under "Where Claude works".

### What Neon can run itself

- **Build runs** (`--mode accept-edits`) have a command shell in a sandbox, with the owner's own Antigravity settings. Do not change those settings. The sandbox blocks web requests, and reading and writing outside the workshop. Only programs in `C:\Program Files` can be used from there.
- **Review runs** (`--mode plan`) are not tested with a shell, so run the checks yourself and put their results into the brief. Add to the brief: "You have no command shell in this run, and a shell call would end it. Use only your file tools."
- **Blender**, with the script and its results in a folder of the workshop:
  `& 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' --background --factory-startup --python-exit-code 1 --python .\<folder>\script.py -- "$PWD\<folder>"`
- **Godot** lies in the owner's user folder, which the sandbox cannot read. Copy `C:\Users\aless\bin\godot47` once to `.agy_tools\godot47` in the workshop, and list `.agy_tools/` in `.git\info\exclude`. Start it like this, in one command, which also keeps the owner's savegame out of reach:
  `$u="$PWD\.agy_tools\user"; $env:APPDATA=$u; $env:LOCALAPPDATA=$u; $env:TEMP=$u; $env:TMP=$u; & .\.agy_tools\godot47\Godot_v4.7-stable_win64_console.exe --headless --path . --script res://tools/<name>.gd`
  The mount audit needs `-- --v6-strict` at the end, or it skips G18 to G22. `headless_m2_verify` needs `--fixed-fps 60` before `--script`.
- **After an import** Git shows several hundred changed `.import` files, only because of line endings. Restore them before you read the diff.
- Claude still runs the checks itself before it accepts the work.

## Balancing the two subscriptions

Read what is left before each task: `agy usage --json` for Gemini. Claude's own limits cannot be read by a command, so use the last figures the owner gave.

Compare the share of the weekly limit that is left with the share of the week that is left. The subscription that is further ahead takes the next task that either could do.

- **Default:** Neon builds and reviews. Claude's tokens go to planning, checking, modeling and graphics.
- **Gemini under 15% of its week, or under 20% of its 5 hours:** Sonnet builds. Neon only reviews.
- **Claude running low:** Neon takes all code, tools and tests, and Neon at xhigh effort takes modeling and animating. Claude keeps enough to check the results.
- **Both low:** stop at a safe point, push, and tell the owner when the limits reset.
- **Never spend paid extra credits** on either side unless the owner asks for it.

Keep Claude's share small: let Neon read the large files, and read its diff and report instead of the whole files.

## Where Claude works

Work happens on the owner's PC, so that he can try every change at once. There are no pull requests. Finished work goes straight to `main`, and GitHub is the backup.

| Folder | Use |
| :--- | :--- |
| `C:\dev\princess_racer` | The real game, on `main`. It always starts and can be played. Finished work arrives here. |
| `C:\dev\princess_racer_work\workshops\graphics_animation` | Workshop for graphics and animation steps. |
| `C:\dev\princess_racer_work\workshops\ground_mounts` | Workshop for the ground mounts. |
| `C:\dev\princess_racer_work\workshops\flying_mounts` | Workshop for the flying mounts. |
| `C:\dev\princess_racer_work\output` | Films, pictures and other output of the workshops, one folder per workshop. Never committed. |
| `C:\dev\princess_racer_work\archive` | Older files that are kept. |

Everything for this game that is not the game itself goes inside `C:\dev\princess_racer_work`. Do not create further `princess_racer_*` folders in `C:\dev`.

Claude and Neon build in a workshop, on a `claude/<topic>` branch. Unfinished work and experiments stay there. Each workshop is a clone of its own and belongs to one conversation at a time.

- **When work is finished:** the checks that cover it are no worse than before, the reviews and audits in the table above are done, and the owner has approved what he has to judge by eye.
- **Bring it over.** First merge the newest `main` into your branch in the workshop and run the checks again. Then, in the real folder: `git pull --ff-only`, `git fetch <workshop folder> claude/<topic>`, `git merge --ff-only FETCH_HEAD`, `git push`. If a step refuses because `main` has moved, start again from the first merge. Include the topic's line in the plan.
- **Then make sure the real game starts.** A new script with a `class_name`, or a new or changed `.glb`, texture or shader, needs one import, or the game stops with errors such as "Could not find type". In the real folder, run `godot --headless --import` with `APPDATA` and `LOCALAPPDATA` set to a temporary folder for that command, so that the owner's savegame stays untouched. Restore the `.import` files that changed only in their line endings, check that `git status` is clean, and start the game once with `godot --headless --quit` in the same way. It has to exit with 0 and print no errors.
- **Then renew the build.** After every change on `main` that goes into the game, run `python tools/build_windows.py` in the real folder. It imports, so it covers the step above, and renews the one `.exe`, `builds\PrincessCombatRacer.exe`. It takes about five minutes. The work is not finished until it prints `BUILD OK` or `BUILD IS CURRENT`. If it fails, the last working `.exe` stays: fix the cause or tell the owner. A conversation that cannot run it (in the cloud) says so, so that one on the PC does. Never put another build anywhere.
- **The build also cleans up.** It removes test pictures, films and logs older than 14 days from `test_output` and from `output` and the workshops' `test_output` in `C:\dev\princess_racer_work`. Put an empty file named `KEEP` into a folder that has to stay.
- **One writer at a time in the real folder.** Before you change anything in the real folder, run `git status` and look for recent changes that are not yours. If someone else is working there, wait. Never commit, stash, reset or overwrite changes that are not yours. Two topics that need the same file run one after the other.
- **Small fixes** that need no experiment can be made directly in the real folder.
- **Backup.** Push an unfinished branch to GitHub at the end of a work session, by naming the repository address.
- **When the PC is off,** Claude can only prepare text and code in the cloud, on a `claude/<topic>` branch on GitHub.
- Never force-push, and never rewrite a branch that Claude did not create.

## Several conversations at once

- **Own files.** Ground mounts: everything about pony, horse, unicorn, kirin and lion, `mount_base.glb`, `rig_accessory_chain.py`, `mount_character.gd`, `mount_fur_physics_modifier_3d.gd` and `headless_mount_audit.gd`. Flying mounts: everything about Pegasus, griffin, wyvern, alicorn and dragon, and `mount_winged_base.glb`.
- **A change in a file that belongs to the other conversation:** tell it first, keep the change small, and bring it to `main` soon.
- **`bootstrap_canonical_mounts.py`** is used by both. Put new functions in a helper file next to it that it imports, and touch only the parts for your own mounts.
- **Shared textures** (`assets/mounts/masks/tex_*`) stay as they are unless both conversations agree. `mounts_manifest.json` is generated: after a merge conflict, build it again.
- **The plan:** each conversation edits only its own status section. `CLAUDE.md`, `AGENTS.md` and `.agents/` are changed by the conversation that runs the project setup.
- **One long render at a time.** Check for running Blender and Godot processes before you start a video capture.

## Files that need care

- **The plan:** `implementation-plan.md` is Claude's to keep current. Update the status in the same commit as the work. Keep it under 25 KB: when a milestone or sprint is finished, move its details to `docs/milestones_archive.md`.
- **Design and rules:** `AGENTS.md`, `.agents/`, `architecture.md`, `game-design.md`, `storyboard.md` and `docs/` change only when the owner asked for what the change says.
- **Binary files** (`.glb`, `.blend`, `.vrm`, `.png`): Git cannot merge them. Only one task at a time may touch a given file.
- **Generated files:** `.tres` files in `data/`, card images in `scenes/ui/art/cards/`, `*.import` and `*.uid`. Commit them only when the task changed their source, never when they only come from a re-import. A new script's own `.uid` file does belong in the commit.
- **Rider envelopes** (`assets/mounts/rider_envelopes/`, about 80 MB) are generated and not in Git. A fresh clone has none, and a folder that still had them from Git loses them when it takes the commit that removed them. If that merge stops because of these files, run `git checkout -- assets/mounts/rider_envelopes` and merge again. Without them the Blender mount builder and the mount audit only warn and skip the clearance to the rider. Create them after the first import, after that merge, and again after a mount's `.glb` changes: `godot --headless --script res://tools/export_rider_envelopes.gd` (one mount: `-- --mount=mount_pony`).
- **`project.godot` and `export_presets.cfg`:** only a line that the task needs.

The largest scripts, such as `character_creator.gd`, `princess_character.gd`, `mount_character.gd` and `anime_toon_uber.gdshader`, are changed by many tasks. Prefer a new file with a small hook over edits spread through them, and never reformat them.

## Checks

The project targets Godot 4.7 stable and Blender 5.3. A fresh clone has no `.godot/` cache, so import first:

```
godot --headless --import
godot --headless --quit
godot --headless --script res://tools/<name>.gd
```

`python tools/run_checks.py --scope all` runs all checks and prints one line for each. `--scope <part>` runs a part, such as `fast` or `mounts` (`--help` lists them), and `--only <name>` a single one. The full output is in `test_output/check_logs/`. Prefer it to single calls: it runs the mount audit in strict mode and the wardrobe check at a fixed frame rate, and it notices errors that Godot reports with exit code 0.

The first import of a fresh clone can crash inside Godot (signal 11). Run it again, and check that it exits with 0 before running anything else.

The validators are `headless_*.gd` and `verify_shaders.gd` in `tools/`. Some can already fail on `main`. Run them on `main` first and compare, so that an existing failure is not blamed on the change or hidden by it.

Run the checks in `tools/` that cover the change. The scripts that render images need a Vulkan GPU, so do not claim a visual check that was not run. The owner's approval gates (`docs/QUALITY_GATES.md`) apply to Claude's work too.

Say in the commit message which checks ran and which could not.
For work built by Neon, also name the model and the result of the review.
