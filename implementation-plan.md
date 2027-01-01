# Implementation Plan — Princess Combat Racer

**Status Legend:** `[x]` Verified complete in project (checks passing) | `[~]` In progress / partially implemented / open check failure | `[ ]` Not started

## Current Verified State Snapshot (2026-12-30)

All checks: `python tools/run_checks.py --scope all`. On 2026-12-30, 7 of 9 passed. The two failures belong to Milestone 3.

**Loading screens (2026-12-31):** every screen change and the start show one loading screen with a progress bar (`scripts/ui/royal_loading_screen.gd`). The Proving Grounds build runs over many frames behind it. Time it with `tools/perf_loading_transitions.gd`, windowed.

**Mounting lag (2026-12-31):** pressing E froze the game twice for about 1.4 s. The mounted cloth now settles on the GPU (`warm_start_mounted_drape`); worst frame 30-41 ms. The headless checks still run the CPU path, so judge the mounted drape in a windowed run.

**Charged power moves (2026-12-31, approved by the owner):** in the Proving Grounds a charged hit throws the patrol knight in an arc and breaks the straw dummies. A full charge adds half a second of slow motion, a close-up and a large effect of light, and every hit has a sound. `scripts/combat/charged_moves_3d.gd` directs it, `headless_charged_moves_verify.gd` checks it. A charge lasts as long as the button is held, also while she runs, jumps, rolls or rides (2027-01-01): `charge_carry_pose.gd`, checked by `headless_held_charge_verify.gd`.

**New shoes (2027-01-01):** 12 remodelled pairs, stockings with a foot; approved, in `main`.

**Wardrobe fixes (2026-12-31):** custom colour pickers no longer crash the wardrobe or Royal Stables, makeup pickers stay open, 13 blank outfit cards are redrawn, and the gloves and wrists view shows the hands. Checked by `tools/headless_wardrobe_ui_verify.gd`. Open: dresses that replace top and skirt (another conversation).

| Area / Milestone | Status | Verified Checks & Current Notes |
| :--- | :---: | :--- |
| **Milestone 0** — Base Princess Rig & 12 Canonical UV Masks | `[x]` | `headless_uv_mask_audit.gd` **`EXIT 0`** (`12/12` masks). `headless_fit_test.gd` passes base rig (`99/99` bones, `42/42` morphs, `6/6` sockets, frozen SHA-256 `C310044C...`, `0` cranium violations), shoes, twin-braid symmetry, wooden armory, and equestrian suspension — *the script exits `1` on `Gate P6d` (wing `7 mm` too close) and `Gate P6f` (lance crosses a wing), both on `mount_pegasus.glb` and part of Milestone 3*. |
| **Milestone 1** — Engine Scaffold, Shaders, Hair & Character Creator | `[x]` | `verify_shaders.gd` **`EXIT 0`** (`24/24` shaders), `headless_settings_shader_verify.gd` **`EXIT 0`**, `headless_m1_verify.gd` **`EXIT 0`** (`42` hair modules / `3,150` combos, `9` orthogonal 3D body handles, `Skin.duplicate()`, JSON persistence). |
| **Milestone 2** — Garment Fitting Pipeline & 14-Slot Royal Wardrobe | `[x]` | `145/145` items across `14` slots (`84` garments + `61` accessories), `5x` 2K couture atlases, `0` CPU-skinned body/inter-layer penetrations, `Option C` restyling & JSON round-trip verified; wardrobe with wind confirmed fine by owner on `2026-12-30`; `headless_m2_verify.gd` **`EXIT 0`**. |
| **Milestone 3** — 10-Mount Roster, Rigs, Configurator & Rework | `[~]` | Roster, configurator, rider and checks are built. Pony, horse, unicorn and kirin are new and approved. Open: the lion is being built new, visual faults on griffin, wyvern and dragon, `7 mm` wing clearance on Pegasus, manes and fur of the flying mounts, and their approvals. `headless_mount_audit.gd --v6-strict` exits `0`, `headless_fit_test.gd` exits `1` with `P6d` and `P6f` on Pegasus. Status and approvals: Milestone 3 below. |
| **Royal Proving Grounds** (Cross-Milestone Playable Sandbox) | `[x]` | Wired to Main Menu Blade #2 (`Royal Proving Grounds`). `headless_proving_grounds_verify.gd` **`EXIT 0`** (`T1–T8`, `R11–R12`, `M1`, `F1`, `W1`, `A1`, `L1`, `H1`, `F2`, `C1`) & `headless_road_and_path_audit.gd` **`EXIT 0`** (`R1–R10`, `R13`). Contributes verified foundations to **Milestones 4, 5, 8, and 9** (mapped in `docs/milestones_archive.md`). |
| **Milestones 4, 5, 8, 9** — Racing, Combat, Hub & Flight | `[~]` | Core locomotion, Countryside `.glb` track kit, wooden practice combat, on-foot explorer, and 120 Hz flight systems verified inside **Royal Proving Grounds**; dedicated Track G1 race scene, `RaceDirector` race flow/HUD, Dual-HP & 5 final weapons, full 3D Royal Hub, economy/progression, and 8-flyer `headless_flight_test.gd` remain `[ ]`. |
| **Milestones 6, 7, 10, 11** — Rivals, Real Mobs/Snatch, Cups, Release | `[ ]` | Not started (`scenes/hub/` and `assets/rivals_and_princes/` empty; no Tracks G1–G3 or S1–S3 race scenes yet). |

---

## Roadmap Overview
* **Wave 0 (Autonomous Canonical Asset Bootstrap):** `[x]` Milestone 0 (Sprints 0.1–0.2) — Unblocks all downstream character, shader, hair, and wardrobe sprints with zero human-in-the-loop modeling gaps.
* **Wave 1 (Character, Wardrobe Restyling & Mounts Configurator Foundation):** `[~]` Milestones 1–3 (Sprints 1.1–3.7) — `[x]` Godot 4.7 scaffold, 24 Anime Toon/Environment Shaders, Princess Character Creator (9 orthogonal 3D body handles + 42 modular hair items), `[x]` 14-slot 145-item Wardrobe & Kid-Simple Restyling (`Option C` Floating Paintbox; wardrobe with wind confirmed fine `2026-12-30`), and `[~]` **10-Mount Canonical Rigs (5 Terrestrial & 5 Flying, Base & Elite), Mounts Configurator, Mounted Rider IK & Active Mount Rework (Sky polish + modular fur/manes)**.
* **Cross-Milestone Playable Sandbox (Royal Proving Grounds):** `[x]` `res://scenes/tracks/royal_proving_grounds.tscn` — Live playable dual-division sandbox & reusable Track Kit showcase validating features owned by **Milestones 4, 5, 8, and 9**.
* **Wave 2 (Track G1 Production-Quality Racing & Mounted Combat Slice — Zero Greyboxes):** `[~]` Milestones 4–7 (Sprints 4.1–7.2) — Track G1 (*Fantasy English Countryside* race course built on the verified Proving Grounds sculpted `.glb` kit), Dual-HP Combat & 5 final weapons, Stuffed Dummies → Real Mobs, 7 Rival AI Racers, and Prince Snatch Climax.
* **Wave 3 (3D Royal Hub, High Eyrie Progression, Aerial Flight Engine & Economy):** `[~]` Milestones 8–9 (Sprints 8.1–9.3) — 3D Royal Hub & High Eyrie Sky-Dock integration, Boutique/Stables progression locks, Royal Wing License, **120 Hz Aerial Flight Engine** for the Sky-Wing Division (**Pegasus**, **Griffin**, **Wyvern** base trio + **Alicorn** & **Sovereign Dragon** elites), Audio & Juice.
* **Wave 4 (Ground & Sky Championship Cups + Release):** `[ ]` Milestones 10–11 (Sprints 10.1–11.2) — Ground Cup Tracks G2–G3 (*Ironcrest*, *Warlock's Descent*), Flight-Gated **Sky-Wing Regatta Cup** Tracks S1–S3 (*Reedcrown Valley*, *Nimbus Skyway*, *Stormspire Eyrie* + *High-Sky Kingdom Regattas*), Shader Baker pre-compilation, dual Ground & Sky 8-racer 60 FPS soak & release packaging.

---

## Claude Workstream: Graphics & Animation Steps
Claude directs the whole project (see `CLAUDE.md`). Each step is built on its own `claude/...` branch and goes straight to `main` when it is finished. The owner starts each step. The step numbers follow the owner's document "Princess Racer: closing the gap to AAA anime games".

* **Neon builds the code of a step when Claude hands it over.** Models, shaders, animations and effects are built by Claude Opus, with Neon X-high as the backup for modeling and animating.
* **An Antigravity conversation that the owner starts does not build these steps.** If a task needs one of them, tell the user.
* **Claude updates the row here in the same commit as the step.**

| Step | What changes | Main files | Waits for | Status |
| :---: | :--- | :--- | :--- | :---: |
| 1 | **Living face:** ten looks in an extra model file, blinking, eyes that lead into a turn. What happens in the race changes her look; surprised and worried are not used yet | `scripts/character/princess_living_face.gd`, `tools/blender_mcp/living_face/` | - | `[x]` |
| 2 | **Hits with force:** she steps in, leaps or draws back, so that the weapon touches its target. A short freeze, sparks, a trail behind the blade and a small push of the camera. In the saddle the blow lands when the target is beside her | `scripts/combat/melee_*.gd`, `weapon_trail_3d.gd`; `lance_attack_pose.gd` and `combat_footwork_pose.gd` in `scripts/character/`; check `headless_hit_feedback_verify` | - | `[x]` |
| 3 | **Camera that feels speed:** a pulse with the stride, lean in bends, speed lines and blurred edges on a boost, a slider for each | `scripts/racing/racer_chase_camera_3d.gd`, `scripts/ui/royal_settings_panel.gd`, `scripts/autoloads/save_manager.gd`, new overlay shader in `shaders/` | - | `[ ]` |
| 4 | **Rider who looks ahead:** her head turns into the bend or towards a rival (keeping it level belongs to the new gallops) | `RiderSeatedModifier3D` in `scripts/racing/mount_character.gd` | new gallops of the ground mounts | `[ ]` |
| 5 | **Dust at every hoof strike:** dust, grass and splashes where each hoof lands, longer trails in a drift | `scripts/racing/racer_entity.gd`, new effect script in `scripts/racing/` | - | `[ ]` |
| 6 | **Relaxed stance:** breathing, shifting weight, soft hands and a glance around, in the game and in the menus | `scripts/character/princess_character.gd`, `scripts/character/princess_animation_controller.gd` | - | `[ ]` |
| 7 | **Real jumps and changes of pace:** the existing jump movement while racing, backward steps in reverse, each new pace starts on the matching leg | `scripts/racing/mount_character.gd` (`update_motion_visuals`), `scripts/racing/racer_entity.gd` | new gallops of the ground mounts | `[ ]` |
| 8 | **Shadow under the feet:** a soft dark patch under shoes and hooves, also in the shade | new script in `scripts/character/`, hooks in `scripts/racing/racer_entity.gd` and `scripts/character/on_foot_explorer_controller.gd` | - | `[ ]` |
| 9 | **Visible faults:** her hair shows the picked colour, without white strips and burnt orange; all four blush styles are soft | `shaders/painted_hair.gdshaderinc`, `scripts/character/hair_rig_helper.gd` | - | `[x]` |
| 13 | **Princess who reacts:** hit, fall, get up, mount, dismount, cheer and win | new clip file in `assets/characters/princess_base/` (`princess_animations.glb` stays as it is), `scripts/character/princess_animation_controller.gd` | - | `[ ]` |
| 14 | **Steps that match her speed:** walk, run and sprint that plant her feet, also on slopes and stairs | `scripts/character/princess_animation_controller.gd`, `scripts/character/on_foot_explorer_controller.gd` | - | `[ ]` |
| 15 | **Layered hair:** separate painted locks with thin ends, one hairstyle first | one new style in `assets/characters/hair/` and `data/hair/`, `scripts/character/anime_hair_physics_modifier.gd` | - | `[ ]` |
| 16 | **Clothes with depth:** thick hems, folds and a fine weave, one outfit first; the movement in the wind stays as approved | one outfit in `assets/characters/garments/`, `shaders/anime_toon_uber.gdshader` | - | `[ ]` |
| 17 | **Light that fits the place:** green under trees, blue at the water, gold at dusk | `apply_atmosphere_params` in `scripts/character/princess_character.gd` and `scripts/racing/mount_character.gd`, `scripts/racing/royal_proving_grounds.gd` | - | `[ ]` |
| 18 | **Effects in one drawn style:** boosts, magic, splashes, petals and impact stars from one set | new sprite set in `assets/`, `scripts/racing/racer_entity.gd`, `scripts/combat/princess_combat_controller.gd` | - | `[ ]` |

Steps 10, 11, 12 and 21 are about the mounts. Step 11, the new gallops, is part of the ground mounts under Milestone 3; the others wait until the owner asks for them. Steps 19, 20, 22 and 23 are not assigned yet.

**Landscape in the look of an anime film** (the owner chose it on 2026-12-31): the Royal Proving Grounds have painted trees, bushes and flowers of 18 kinds, painted ground, stone and mountains, a brook that mirrors its banks and the sky, brush strokes on the distant meadow, and paint on distant things as Soft Dabs, Brush Strokes or Crisp Patches (a choice and three sliders in the graphics settings). Castle, aqueduct, the rocks at the brook, and cliff and terrace of the flying mounts' platform are new models; build both again when their hill changes (`build_eyrie_*.py`). Code: `scripts/racing/paint*.gd`, `fine_ground.gd`, `shaders/painted_*`; `tools/blender_mcp/painted_flora/` builds the models and their pictures. Another track gets the look by building a `PaintedLandscape` as `royal_proving_grounds.gd` does. In `tools/headless_proving_grounds_verify.gd`, gate C1.i keeps the road free, and M1.o to M1.r check that a called mount finds room and a way out, and that water splashes only in the brook.

Fixed between the steps: the quiver lies on her right hip (`scripts/character/quiver_on_hip.gd`, check `headless_quiver_verify`). On foot, mantles, capes and long coats hang around her body when she runs and turns, and her legs don't jump at the start and end of a sprint (`continuum_cloth_lattice.gd`, `layered_cloth_physics_modifier.gd`, `cloth_arm_guard.gd` and `princess_animation_controller.gd` in `scripts/character/`, check `headless_cloth_run_verify`). Small audit leftovers: a gown shows through the mantle for a moment after she stops or rolls, a knee through the front of short light skirts in a sprint, the sword handle through the mantle.
Added at the owner's request: four one-piece dresses on their own Dress tab, which replace top, corset and skirt (approved 2026-12-31; `tools/blender_mcp/build_dresses.py`). The dresses tuck under long coats and capes (`tools/blender_mcp/dress_coat_tucks.py`); in the saddle short skirts still lie over the coat at the thighs.

**Outfit fit** (the owner's playtest, 2027-01-01): `scripts/character/garment_body_fit.gd` pushes every garment out of her body and of the layers under it for her body shape, on foot and in the creator (once a dragged handle is let go), and her back hair lies over the mantle (`tools/headless_outfit_fit_verify.gd`). Open: hair is fitted to the hanging mantle, not the moving one; tops meet her only roughly behind the armpit at full softness.

---

## Progression: Princes, Tiers, Castle

The owner approved the plan on 2027-01-01 (Claude Doc "Princes, outfit tiers and castle progression"). Each step ends in a playable build.
`[x]` 1 tier badges and filter in the wardrobe (`data/progression/outfit_tiers.json`; add new piece ids there) · `[x]` 2 character list (`scripts/progression/character_roster.gd`; old saves stay as a backup) · `[x]` 3 creation steps, Free and Standard (castle stored only; Standard keeps base pieces and two mounts) · `[x]` 4 ribbons, princes, craft levels and locks (numbers in data/progression/economy.json; only the tailor has an effect) · `[x]` 5 solo race (one lap of the Proving Grounds on the ground mount; pays place "solo_race_place" in economy.json) · `[x]` 6 rivals and tailor prince ("Tailor Race"; rivals only follow the road, the prince is a portrait; solo race pays "solo_race_ribbons") · 7 cottage castle as main screen (in progress: "My Castle (preview)" with lighting choices is playable; next animals, tier models, then the menu swap after the owner's OK) (owner, Jan 1: the castle looks ever cooler and more luxurious as her craft levels and unlocks grow; looks only, for all three castles) (later quality pass, owner Jan 1: Meadowbrook and Golden Forest look too alike; the cottage models and textures are below the landscape's quality; do it before the tier models) · 8 princes in the castle · 9 palace and tower · 10 themed tracks · later: weapons and shields.

## Races: Tension and Tactics

Asked by the owner on 2027-01-01 after trying the race. `[x]` 1 limited sprint in Solo and Tailor Race, rivals too (`data/racing/sprint_stamina.json`; he has not yet judged the feel) · `[x]` 2 obstacles to jump or dodge (`data/racing/obstacles.json`) · `[ ]` 3 mobs that slow riders and fight rivals · `[ ]` 4 princesses bump and attack each other.

Noted by the owner on 2027-01-01, not yet analysed: `[ ]` easy, medium and hard difficulty for races. Found in his second test: the mount stops dead at the broken river crossing and on low road edges; wanted as options: a guide to the next gate and railroading like Mario Kart (proposals first).

## Audio Phase: All Sounds and Music

Noted by the owner on 2027-01-01, not yet analysed: `[ ]` a phase that adds all sound effects (the princesses too, for example when hit) and music. Allowed sources: CC0 assets, the Suno MCP and the ElevenLabs API.

## Finished: Milestones 0–2, Sprints 3.1–3.4 and the Royal Proving Grounds
How they were built, their checks and which later milestone reuses each part of the Proving Grounds: `docs/milestones_archive.md`.

---

## Wave 1: Mounts

### `[~]` Milestone 3: Canonical 10-Mount Roster, Smooth Animation Rigs, Mounts Configurator & Rider IK *(OPEN — Active Mount Rework In Progress)*
**Goal:** Deliver a playable 60 FPS **Mounts Configurator** (*Royal Stables & High Eyrie*) featuring **10 fixed, high-craft, ultra-smoothly animated mounts** across Terrestrial and Flying divisions (**3 Base Terrestrial**: `Pony`, `Horse`, `Unicorn` + **2 Elite Terrestrial**: `Celestial Kirin`, `Sun-Mane Royal Lion`; **3 Base Flying**: `Griffin`, `Wyvern`, `Pegasus` + **2 Elite Flying**: `Alicorn`, `Sovereign Dragon`), dynamic multi-region color/pattern customization, JSON persistence, and Mounted Princess `IKModifier3D` saddle integration.

> **Milestone Gate Rule:** Milestone 3 remains **OPEN** until all mount checks (`headless_mount_audit.gd --v6-strict` with fresh `G23r` rider envelopes on all 10 mounts, `headless_fit_test.gd` `Gate P6f` mounted-combat clearance, and `asset-step-auditor` + Human Gate B/C video sign-offs) pass.

#### `[~]` Sprints 3.5–3.7 — Mount, Mane & Hair Rework (Gates A, B & C)

##### Status: ground mounts (pony, horse, unicorn, kirin, then the lion)
* 2027-01-01: pony, horse, unicorn and kirin are built new after their approved sheets and are on `main`. The owner approved models and animations (Gates B and C). How they are built, and what to do when a mount gets new paint: `docs/milestones_archive.md`, Sprint 3.5.
* Next: the lion. The owner finds him worse than the other four now, so he is being built new too. He is not on `main` before his reviews, his audit and his own Gates B and C.

##### Status: flying mounts (Pegasus, alicorn, griffin, wyvern, dragon)
* All five rebuilt with `build_sky_mounts.py`, mane and fur too (Gate B); movement (Gate C) is next.
* 2027-01-01, on `claude/project-thread-mxd26z`: all five are built. Pegasus, alicorn and griffin are repaired after their Opus audit. Next: dragon and wyvern (Neon, Opus audit), films.

##### Approvals by the owner (state of 2027-01-01)
| Mount | A: references | B: model on video | C: animations on video |
| :--- | :--- | :--- | :--- |
| Pony, horse, unicorn, kirin | approved | approved | approved |
| Lion | approved | open, is being built new on the owner's feedback | open |
| Pegasus | body approved, mane not started | open | open |
| Alicorn | body and mane approved | open | open |
| Griffin, wyvern, dragon | body approved, fur and crest not started | open, rejected by the audit | open |

##### Notes for this work
* `docs/handover/MOUNT_NOTES_2026-12-30.md`: faults found and how to fix them, next steps in order ("Priority 1" and "Priority 2"), commands.
* `docs/handover/mounts_configurator/` and `docs/handover/w3_mount_fur_and_manes/`: approved references, audit findings, measurements.

---

## Wave 2: Track G1 Ground Racing, Dual-HP Combat, Rivals & Prince Snatch Slice

### `[~]` Milestone 4: Track G1 (*Fantasy English Countryside*) Production Track Kit & Polymorphic Mount Handling
* **`[~]` Sprint 4.1 (Core Locomotion Verified in Proving Grounds; Race Integration Open):**
  * `[x]` Polymorphic `RacerEntity` `LocomotionController` interface (`GroundLocomotionController` Jolt suspension + `AerialLocomotionController` active), arcade controls + optional assists, 3-tier Drift-Gallop boosts, jump ramps, `RacerChaseCamera3D` camera juice, and reactive hoof/drift/water/petal VFX verified in Proving Grounds (`headless_proving_grounds_verify.gd` `EXIT 0`).
  * `[ ]` Full race-mode countdown, multi-racer collision/drafting tuning, and Track G1 soak verification.
* **`[~]` Sprint 4.2 (Production Countryside `.glb` Kit & `R1–R13` Gates Verified in Proving Grounds; Track G1 Scene & Race HUD Open):**
  * `[x]` Sculpted `.glb` **Fantasy English Countryside** environment kit (`34` `.glb` assets), 2K painted height-blended terrain/road textures, `TrackSplineRibbon3D`, wildflower/tree clusters + octahedral distant-forest impostors, 360° painted anime sky + Alpine Cathedral Horizon, 1:1 Creator-stage 3-point lighting + `anime_screen_crease.gdshader`, and `R1–R13` QA gates verified in `royal_proving_grounds.tscn` (`headless_road_and_path_audit.gd` `EXIT 0`).
  * `[ ]` Dedicated 3-act **Track G1: *Fantasy English Countryside — "Meadowbrook Royal Chase"*** scene (`scenes/tracks/`), `RaceDirector` strict `RaceDomain` (`GROUND` vs. `SKY`) entry gating & 3D `Curve3D` race progress tracking, and 1P/2P In-Race HUD (`docs/UI_STYLE_GUIDE.md` §5.5).

### `[~]` Milestone 5: Dual-HP Combat (*Tumble* / *Winded*), 5 Weapons & Stuffed Dummy Range
* **`[~]` Sprint 5.1 (Wooden Practice Combat Verified in Proving Grounds; Final 5 Weapons & Clash Open):**
  * `[x]` `PrincessCombatController` (mounted & dismounted), 3 wooden practice weapons (`wooden_sword`, `wooden_lance`, `wooden_bow` + quiver & blunt arrow), Tier 0/1/2 Hold-to-Charge primary/secondary attacks, Option A1–A3 converged bow aiming, and Option L1–L3 melee target lock verified in Proving Grounds (`headless_proving_grounds_verify.gd` `EXIT 0`).
  * `[ ]` Complete 5 tournament weapon classes (Sword/Saber, Jousting Lance, Magic Wand/Staff or Recurve Bow, Flail/Scepter Mace, Battle Parasol/War-Fan with directional block/reflect), Weapon Clash, and full hitbox/hurtbox racer-vs-racer combat state machines.
* **`[~]` Sprint 5.2 (Sculpted Training Targets Verified in Proving Grounds; Dual-HP & Stuffed Prince Open):**
  * `[x]` Sculpted Scarecrow Knight dummies (`TrainingDummyTarget3D`), archery bullseyes (`ArcheryBullseyeTarget3D`), dynamic Clockwork Ground Patrol Knights (`DynamicPatrolDummy3D`), and Winged Aerial Sky-Target Drones (`AerialSkyTargetDrone3D`) verified in Proving Grounds.
  * `[ ]` Dual-HP gauges (*Tumble* posture break vs. *Winded* stamina drain & anti-DNF recovery), Track G1 dummy placement, and stuffed target Prince.

### `[ ]` Milestone 6: 7 Rival Princess AI Racers & Track G1 Art Pass
* **`[ ]` Sprint 6.1:** Implement the complete **7 Rival Princesses** (presets built on `base_princess.glb` + signature outfits/mounts/AI combat personalities defined in `storyboard.md`).
* **`[ ]` Sprint 6.2:** Full anime environment art pass on Track G1 (*Fantasy English Countryside*) while maintaining `< 16.6 ms` frame times with 8 active mounted racers.

### `[ ]` Milestone 7: Real Track Mobs, Hazards & The Prince Snatch Climax
* **`[ ]` Sprint 7.1:** Replace Track G1 stuffed dummies with animated real mobs and hazards (`04_mobs_and_obstacles/03_*`).
* **`[ ]` Sprint 7.2:** Implement Act 3 Carriage / Tower **Prince Snatch Climax** (Track G1 target: **Prince Cedric of Meadowbrook**), side-saddle passenger carry physics, sprint-to-altar finish, and Podium cutscenes.

---

## Wave 3 & Wave 4: Royal Hub, Sky-Wing Flying Mounts, Two-Division Cups & Release

### `[~]` Milestone 8: 3D Royal Hub, Royal Stables & High Eyrie Sky-Dock Integration
* **`[~]` Sprint 8.1 (On-Foot Explorer & Paddock/Eyrie Prototypes Verified in Proving Grounds; Royal Hub Scene Open):**
  * `[x]` Reusable `OnFootExplorerController` (`player_explorer.tscn`), `PrincessFootLocomotionModifier3D`, and live 10-mount `PaddockMountStation3D` stalls (Courtyard Pavilion + `+22 m` Celestial High Eyrie Colonnade) verified in Proving Grounds.
  * `[ ]` Dedicated 3D Royal Hub courtyard (`scenes/hub/`), Dressmaker Boutique, Armory, Trophy Pavilion, and two-division Championship Cup Board displaying **Ground Races** and locked **Sky Races** (*"Requires an Unlocked Flying Mount"*) styled per `docs/UI_STYLE_GUIDE.md` §5.4.
* **`[ ]` Sprint 8.2:** Embed the Milestone 3 **Mounts Configurator** directly into the 3D Hub's **Royal Stables** (Terrestrial Mounts) and **High Eyrie Sky-Dock** (elevated launch terrace above the Stables wired to `SaveManager.has_unlocked_flying_mount()`, dual equipped `Ground Mount` / `Sky Mount` slots, progression unlock badges, and the Royal Wing License starter choice stage).

### `[~]` Milestone 9: Economy, Royal Wing License & 120 Hz Aerial Flight Engine
* **`[ ]` Sprint 9.1 — Economy, Royal Wing License & Elite Mount Progression Gates:**
  * Implement Royal Ribbons & Star Oats economy, Prince Boon passive perks, dual-path **Royal Wing License** unlock trigger (Track G2 win OR Star Oats milestone), starter flyer claim UI (**Pegasus, Griffin, or Wyvern**), and campaign progression unlock gates for Elite Terrestrial and Elite Flying mounts (**Alicorn** & **Sovereign Dragon**).
* **`[~]` Sprint 9.2 — 120 Hz Flight Engine, `WingClearanceModifier3D` & Wingspan Camera (**Human Taste Gate 2**):**
  * `[x]` Core `AerialLocomotionController` (120 Hz energy flight, cliff leap/takeoff, Option F1/F2/F3 flight modes, Air-Brake Sky-Drifts, Low-Altitude Skim Rush, inward banking, solid aerial Jolt collisions, `WindRoadAssist`), `WingClearanceModifier3D` (asymmetric inside-wing wall tuck & dive fold), `WingtipWakeRibbon3D`, `FlightCamera3D`, `WindBellRing3D` 8-ring sky circuit, and `ThermalUpdraftColumn3D` verified in Proving Grounds (`headless_proving_grounds_verify.gd` `EXIT 0`).
  * `[ ]` Author `res://tools/headless_flight_test.gd` (8-flyer multi-height soak & strict Ground/Sky unlock gating), verify all 5 Flying Mounts post-Milestone 3 rework, and pause for **Human Taste Gate 2** in-flight contact-sheet & video review.
* **`[ ]` Sprint 9.3 — Aerial Combat, Mid-Air Anti-DNF Recovery & Sky Audio Juice:**
  * Implement Flying Mount primary & signature attacks (Gale Buffet / Valkyrie Sky-Dive, Talon Swoop / Screech & Pounce, Barbed Tail-Lash / Stormscale Blitz, Cinder Breath / Sovereign Ember Jet), 3D ellipsoidal Auto-Flank weapon targeting, mid-air *Aerial Swoop-Catch* & *Gliding Catch-Breath* recovery, turn-panned ground-skim wind rush, musical Wind-Bell harmonics, and hit-stop juice.

### `[ ]` Milestone 10: Ground Royal Cup & Flight-Gated Sky-Wing Regatta Cup Expansion
* **`[ ]` Sprint 10.1 — Ground Royal Cup Tracks G2 & G3:**
  * Author **Track G2 (*Ironcrest Citadel — "Forgefire Viaduct"*)** + **Prince Alaric** (triggers Royal Wing License) and **Track G3 (*Warlock's Descent — "Thornspire Gauntlet"*)** + **Prince Dorian** (completes Ground Cup toward the Elite Terrestrial Mount).
* **`[ ]` Sprint 10.2 — Sky-Wing Regatta Cup Tracks S1 & S2 (Flight-Gated):**
  * Author **Track S1 (*Reedcrown Valley — "Maple Mist & Sea of Clouds"*)** (*Above the Forgotten Kingdom*-inspired 8-flyer cliff-ledge leap, opaque dithered maple canopy cutaway, river waterfall arches, ascending musical Wind-Bell rings through the cloud deck, and Imperial Sky-Barge Snatch of **Prince Kaelen**) and **Track S2 (*Nimbus Skyway — "Celestial Regatta"*)** (cloud-whale thermals and Royal Sky-Galleon Snatch of **Prince Lucian**).
* **`[ ]` Sprint 10.3 — Sky Cup Finale Track S3, High-Sky Kingdom Regattas & 7-Rival Sky AI:**
  * Author **Track S3 (*Stormspire Eyrie — "Sovereign's Roost"*)** + **Prince Cassian** (unlocking the **Higher-Tier Sovereign Dragon**), author **Meadowbrook High-Sky Regatta** & **Ironcrest Cloud-Forge Regatta** aerial ring courses, and wire 7-Rival Sky Mount AI flight/combat personalities.

### `[ ]` Milestone 11: Shader Baker, Dual Ground/Sky 8-Racer 60 FPS Soak & Release
* **`[ ]` Sprint 11.1:** Godot 4.7 Shader Baker pre-compilation (including wing translucency & opaque sightline dither variants) and distance-based spring-bone (`35 m`) + winged-mount/wake (`30 m`) LOD scaling verification.
* **`[ ]` Sprint 11.2:** Execute automated **8-Racer Ground Soak Test** AND **8-Flyer Sky Soak Test** (`< 16.6 ms` locked 60 FPS in Vulkan Forward+ under full wingspan, dual vortex wakes, and cloud-deck load) and package desktop release builds.
