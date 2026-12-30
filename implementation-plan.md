# Implementation Plan — Princess Combat Racer

**Status Legend:** `[x]` Verified complete in project (checks passing) | `[~]` In progress / partially implemented / open check failure | `[ ]` Not started

## Current Verified State Snapshot (2026-12-30)

| Area / Milestone | Status | Verified Checks & Current Notes |
| :--- | :---: | :--- |
| **Milestone 0** — Base Princess Rig & 12 Canonical UV Masks | `[x]` | `headless_uv_mask_audit.gd` **`EXIT 0`** (`12/12` masks). `headless_fit_test.gd` passes base rig (`99/99` bones, `42/42` morphs, `6/6` sockets, frozen SHA-256 `C310044C...`, `0` cranium violations), shoes, twin-braid symmetry, wooden armory, and equestrian suspension — *full script currently exits `1` solely on mounted-combat `Gate P6f` vs `mount_pegasus.glb` (mid-rework in Milestone 3)*. |
| **Milestone 1** — Engine Scaffold, Shaders, Hair & Character Creator | `[x]` | `verify_shaders.gd` **`EXIT 0`** (`24/24` shaders), `headless_settings_shader_verify.gd` **`EXIT 0`**, `headless_m1_verify.gd` **`EXIT 0`** (`42` hair modules / `3,150` combos, `9` orthogonal 3D body handles, `Skin.duplicate()`, JSON persistence). |
| **Milestone 2** — Garment Fitting Pipeline & 14-Slot Royal Wardrobe | `[x]` | `145/145` items across `14` slots (`84` garments + `61` accessories), `5x` 2K couture atlases, `0` CPU-skinned body/inter-layer penetrations, `Option C` restyling & JSON round-trip verified; wardrobe with wind confirmed fine by owner on `2026-12-30` *(note: `headless_m2_verify.gd` still exits `1` on the stale `W1-GPU wind sweep jerk/NaN failure on organza` check itself, which is no longer an open blocker)*. |
| **Milestone 3** — 10-Mount Roster, Rigs, Configurator & Rework | `[~]` | **OPEN — Handed over to Claude (`2026-12-30`).** Handover packs & approved Gate A/B/C refs in `docs/handover/mounts_configurator/` (`d989851d`) and `docs/handover/w3_mount_fur_and_manes/` (`f28cf28a`). `d989851d`: Sky `5/5` passed `--verify-all` & Godot `--v6-strict` (`G1–G35` `0` errors), but `mount_wyvern`/`mount_griffin`/`mount_dragon` visually `REJECTED_ITERATE` by cold-context `Gemini Neon (XHigh)` auditors & `mount_pegasus` misses `Gate P6d` by `7 mm`; Ground Gait V7 rules (`AGENTS.md`, `asset-step-auditor.md`), gates (`G25`/`G36–G38` in `headless_mount_audit.gd`), and runtime stride playback + rider head stability (`mount_character.gd`) are implemented — next step is authoring V7 gaits for `mount_pony`/`mount_horse`/`mount_unicorn`/`mount_kirin` (`mount_lion` exempt & approved at Gates A/B/C). `f28cf28a`: Workstream B `Alt FM2` fur/manes & 120 Hz Cosserat fur physics (`mount_lion` Gates A/B/C approved; `mount_pony` Gates A/B approved & `G1–G35` `0` errors; `mount_kirin` Gate A approved & `G1–G35` `0` errors; `mount_horse`/`mount_unicorn` Gate A approved with `2` & `6` diagnosed `G1–G35` mesh/tack findings to fix before Round 3 Gate B re-capture; `mount_alicorn` Gate A approved). |
| **Royal Proving Grounds** (Cross-Milestone Playable Sandbox) | `[x]` | Wired to Main Menu Blade #2 (`Royal Proving Grounds`). `headless_proving_grounds_verify.gd` **`EXIT 0`** (`T1–T8`, `R11–R12`, `M1`, `F1`, `W1`, `A1`, `L1`, `H1`, `F2`, `C1`) & `headless_road_and_path_audit.gd` **`EXIT 0`** (`R1–R10`, `R13`). Contributes verified foundations to **Milestones 4, 5, 8, and 9** (mapped below). |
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
| 1 | **Living face:** blinking, eyes that lead into a turn, a smile after a win, a wince on a hit | new script in `scripts/character/`, hook in `scripts/character/princess_character.gd` | - | `[ ]` |
| 2 | **Hits with force:** the hit freeze that is already set takes effect, sparks where the blow lands, a trail that follows the blade | `scripts/combat/princess_combat_controller.gd`, `scripts/combat/training_dummy_target_3d.gd`, new trail script in `scripts/combat/` | - | `[ ]` |
| 3 | **Camera that feels speed:** a pulse with the stride, lean in bends, speed lines and blurred edges on a boost, a slider for each | `scripts/racing/racer_chase_camera_3d.gd`, `scripts/ui/royal_settings_panel.gd`, `scripts/autoloads/save_manager.gd`, new overlay shader in `shaders/` | - | `[ ]` |
| 4 | **Rider who looks ahead:** her head turns into the bend or towards a rival (keeping it level belongs to the new gallops) | `RiderSeatedModifier3D` in `scripts/racing/mount_character.gd` | new gallops of the ground mounts | `[ ]` |
| 5 | **Dust at every hoof strike:** dust, grass and splashes where each hoof lands, longer trails in a drift | `scripts/racing/racer_entity.gd`, new effect script in `scripts/racing/` | - | `[ ]` |
| 6 | **Relaxed stance:** breathing, shifting weight, soft hands and a glance around, in the game and in the menus | `scripts/character/princess_character.gd`, `scripts/character/princess_animation_controller.gd` | - | `[ ]` |
| 7 | **Real jumps and changes of pace:** the existing jump movement while racing, backward steps in reverse, each new pace starts on the matching leg | `scripts/racing/mount_character.gd` (`update_motion_visuals`), `scripts/racing/racer_entity.gd` | new gallops of the ground mounts | `[ ]` |
| 8 | **Shadow under the feet:** a soft dark patch under shoes and hooves, also in the shade | new script in `scripts/character/`, hooks in `scripts/racing/racer_entity.gd` and `scripts/character/on_foot_explorer_controller.gd` | - | `[ ]` |
| 9 | **Visible faults:** the straight edge of the blush, white strips on the hair, burnt orange highlights, mottled trunks, pale shrubs | `shaders/anime_toon_uber.gdshader`, `shaders/anime_hair_bangs_stencil.gdshader`, `scripts/racing/track_kit_builder.gd` | - | `[ ]` |
| 13 | **Princess who reacts:** hit, fall, get up, mount, dismount, cheer and win | new clip file in `assets/characters/princess_base/` (`princess_animations.glb` stays as it is), `scripts/character/princess_animation_controller.gd` | - | `[ ]` |
| 14 | **Steps that match her speed:** walk, run and sprint that plant her feet, also on slopes and stairs | `scripts/character/princess_animation_controller.gd`, `scripts/character/on_foot_explorer_controller.gd` | - | `[ ]` |
| 15 | **Layered hair:** separate painted locks with thin ends, one hairstyle first | one new style in `assets/characters/hair/` and `data/hair/`, `scripts/character/anime_hair_physics_modifier.gd` | - | `[ ]` |
| 16 | **Clothes with depth:** thick hems, folds and a fine weave, one outfit first; the movement in the wind stays as approved | one outfit in `assets/characters/garments/`, `shaders/anime_toon_uber.gdshader` | - | `[ ]` |
| 17 | **Light that fits the place:** green under trees, blue at the water, gold at dusk | `apply_atmosphere_params` in `scripts/character/princess_character.gd` and `scripts/racing/mount_character.gd`, `scripts/racing/royal_proving_grounds.gd` | - | `[ ]` |
| 18 | **Effects in one drawn style:** boosts, magic, splashes, petals and impact stars from one set | new sprite set in `assets/`, `scripts/racing/racer_entity.gd`, `scripts/combat/princess_combat_controller.gd` | - | `[ ]` |

Steps 10, 11, 12 and 21 are about the mounts. Step 11, the new gallops, is part of the ground mounts under Milestone 3; the others wait until the owner asks for them. Steps 19, 20, 22 and 23 are not assigned yet.

---

## Wave 0: Autonomous Canonical Asset Bootstrap

### `[x]` Milestone 0: Canonical Base Princess Rig & UV Mask Pipeline
**Goal:** Deterministically construct `base_princess.glb` (`~14k–16k quads`, `99-bone Frozen Master Skeleton`, `42 BlendShapes` — `12 Body + 4 Jaw + 24 Facial Feature + 2 Height`) and bake its 12 pixel-aligned canonical linear UV masks & atlases before Milestone 1 begins.

#### `[x]` Sprint 0.1 — Deterministic Base Princess Bootstrap (`base_princess.glb`)
* **Deliverables (Verified in Project):**
  * Open-licensed CC0 / VRM 1.0 neutral A-pose anime humanoid seed staged at `assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm` (`PROVENANCE.md` recorded).
  * `tools/blender_mcp/bootstrap_canonical_princess.py` normalizes the 55 VRM 1.0 humanoid bones, injects the 44 Canonical Cloth Cage bones (8 radial split-skirt chains + 3 cape chains = **99 bones**), authors socket markers (`HairRoot`, `HeadpieceSocket`, `WeaponGrip_R/L`, `BackHolster`, `PelvisSaddleAnchor`), generates all **42 BlendShapes** (`12 Body + 4 Face/Jaw + 24 Facial Feature + 2 Height`) with the **Cranium Seam Lock**, bakes tangent-smoothed outline vertex colors, and exports `base_princess_cage.blend` + `base_princess.glb`.
  * `res://tools/headless_fit_test.gd` verifies the frozen base rig (SHA-256 `C310044C27F52B6295A27B16997FAE0A93624811C4F38FF26E84CC82942C215B`, `99/99` bones, `6/6` sockets, `31,676 / 32,000` tris, `42/42` morphs, `0` cranium violations, `0` height-hand violations).
* **Exit Criteria:**
  * `[x]` `base_princess.glb` imports cleanly in headless Godot 4.7 (`99/99` bones, `42/42` BlendShapes, zero NaN normals/tangents).
  * `[x]` Cranium hairline vertices exhibit `0.0` displacement across all `Face_*` morphs.
  * `[x]` **Master Skeleton Freeze** active and enforced by SHA-256 checks across `headless_fit_test.gd`, `headless_m1_verify.gd`, and `headless_m2_verify.gd`. *(Note: `headless_fit_test.gd` currently exits `1` on a later Milestone 3/5 mounted-combat check — `Gate P6f` vs `mount_pegasus.glb` — unrelated to the frozen Milestone 0 base rig.)*

#### `[x]` Sprint 0.2 — Canonical UV Texture Mask Baking & Verification
* **Deliverables (Verified in Project):**
  * `tools/blender_mcp/bake_canonical_uv_masks.py` operating directly on `base_princess_cage.blend`.
  * All **12** canonical linear UV masks & atlases present in `assets/characters/princess_base/masks/` (`tex_face_sdf.png`, `tex_face_makeup_rgba.png`, `tex_body_zones_mask.png`, `tex_body_skin_mask.png`, `tex_body_clean_skin.png`, `tex_iris_mask_rgba.png`, `tex_brow_styles_rgba.png`, `tex_face_features_atlas.png`, `tex_lip_detail_rgba.png`, `tex_hair_strand_flow_rgba.png`, `tex_under_tops_atlas.png`, `tex_under_bottoms_atlas.png`).
  * `res://tools/headless_uv_mask_audit.gd` enforces linear import (`srgb = disable`), bilateral SDF symmetry, and zero bilinear edge bleed on body zone IDs.
* **Exit Criteria:**
  * `[x]` `godot --headless --script res://tools/headless_uv_mask_audit.gd` verified **`EXIT 0`** (`best_asym_err=0.00041`, `invalid_pixels=0`, `all 12 canonical masks/atlases verified`).

---

## Wave 1: Character, Shader, Wardrobe & Mount Foundation

### `[x]` Milestone 1: Engine Scaffold, Anime Toon Shader & Character Creator
**Goal:** Ship a playable 60 FPS Character Creator where players customize body, height, face, eyes, makeup, and 3-slot physics-driven modular hair, and persist profiles to JSON.

#### `[x]` Sprint 1.1 — Godot 4.7 Scaffold, Master Toon Shader & Main Menu
* **Deliverables (Verified in Project):**
  * `project.godot` configured for Godot 4.7 `Forward+`, built-in Jolt Physics 3D, AgX tonemapping, `addons/vrm/`, and registered autoloads (`GraphicsManager`, `SaveManager`, `WardrobeDB`, `RaceDirector`, `WindManager`).
  * `res://shaders/anime_toon_uber.gdshader`, `res://shaders/anime_eye_brow_stencil.gdshader`, `res://shaders/anime_hair_bangs_stencil.gdshader`, `res://shaders/anime_eye_iris.gdshader`, `res://shaders/anime_screen_crease.gdshader`, and companion stage/environment shaders (24 shaders total).
  * `res://scenes/ui/main_menu.tscn` + `res://scripts/ui/royal_settings_panel.gd` styled in `Style 1 — Refined Royal Glass` (`RoyalAtelierThemeBuilder`) with unified 3-layer composable anime shader style & optical controls.
* **Exit Criteria:**
  * `[x]` `godot --headless --script res://tools/verify_shaders.gd` verified **`EXIT 0`** (`All 24 shaders loaded and rendered cleanly`).
  * `[x]` `godot --headless --script res://tools/headless_settings_shader_verify.gd` verified **`EXIT 0`**.

#### `[x]` Sprint 1.2 — Base Princess Integration, Orthogonal 3D Body Handles, 42 Morphs & Instance-Safe Height System
* **Deliverables (Verified in Project):**
  * `base_princess.glb` and all 12 UV masks wired into `scenes/entities/princess_character.tscn`, `scripts/character/princess_appearance.gd`, and `scenes/ui/character_creator.tscn`.
  * Real-time customization for all 42 BlendShapes plus upgraded **9 orthogonal 3D outer-silhouette body handles**, vertical Stadiometer rail (`1.48 m – 1.78 m`), floating 2D Body Tone Pad, and Mannequin Peek.
  * Continuous Height scaling (`1.48 m – 1.78 m`) combining `set_bone_rest()` scaling, `Height_Short` / `Height_Tall` BlendShapes, and **per-instance `Skin.duplicate()`**.
* **Exit Criteria:**
  * `[x]` Verified via `headless_m1_verify.gd` (`EXIT 0`: 9/9 handles `0.00000` cross-talk, 8-instance `Skin.duplicate()` isolation).

#### `[x]` Sprint 1.3 — Hair Pipeline Tools, 3-Slot Modular Hair (`42 Modules`), Palettes & JSON Persistence
* **Deliverables (Verified in Project):**
  * `tools/blender_mcp/clean_and_decimate.py`, `tools/blender_mcp/rig_accessory_chain.py`, and `res://tools/anime_import_postprocess.gd`.
  * Expanded beyond the initial 6 archetypes to **14 hair archetypes / 42 modular hair items** (`data/hair/*.tres` + `.glb`) across `Hair_Scalp`, `Hair_Bangs` (opaque stencil-write `1`), and `Hair_Back` (`3,150` combinations including None/Cap-Only) with `AnimeHairPhysicsModifier` continuum hair physics (`max_spring_bones = 18/28`, `0` skull penetrations).
  * Skin tone, dual-gradient iris, hair root-to-tip gradient, RGBA makeup sliders/toggles, and JSON profile persistence (`user://princess_profile.json`).
* **Exit Criteria:**
  * `[x]` `godot --headless --script res://tools/headless_m1_verify.gd` verified **`EXIT 0`** (`42` hair modules, `3,150` combos, continuum physics `calm_drift=0.00000 mm`, `100%`-field JSON round-trip).

---

### `[x]` Milestone 2: Garment Fitting Pipeline & 14-Slot Royal Wardrobe
* **`[x]` Sprint 2.1 — Garment Fitting Automation (`fit_garment_to_princess.py`) & Wardrobe DB:**
  * `tools/blender_mcp/fit_garment_to_princess.py`, `tools/blender_mcp/bake_socket_transforms.py`, and `res://scripts/autoloads/wardrobe_db.gd` implemented and verified (`145/145` `GarmentData` items across **14 slots** — `84` garments + `61` accessories, all 6 `FabricMaterialClass` types, `5x` `2048×2048` neutral linear couture atlases, `0` NaNs, `0` CPU-skinned penetrations across 84 garments × 6 morph extremes and 908 inter-layer pairs, `28/28` worst-case spring joints, 8-Princess `Skin.duplicate()` isolation).
* **`[x]` Sprint 2.2 — Full 14-Slot Royal Wardrobe, Translucent Couture & Continuum Cloth Physics:**
  * Full multi-tier outfit & accessory catalog (`data/garments/`, `data/accessories/`) wired to `anime_toon_uber.gdshader`, `anime_cloth_translucent.gdshader`, `ContinuumClothGpuSolver` (`shaders/continuum_cloth_dat.glsl` Planar-DAT), and `LayeredClothPhysicsModifier3D`.
* **`[x]` Sprint 2.3 — Kid-Simple Wardrobe Restyling (`Locked Option C`) & Boutique Anime Sticker Card Overhaul:**
  * **Verified Implemented:**
    * Legacy `Royal Couturier` UV/custom-tailoring files removed (`clothes_creator.*`, `couture_layer_baker.gd`, `custom_garment_design.gd`, `headless_couturier_verify.gd`).
    * `BoutiqueCardBaker` (`res://scripts/ui/boutique_card_baker.gd`) + `res://tools/generate_wardrobe_resources.gd` render transparent RGBA Boutique Anime Sticker cards (`res://scenes/ui/art/cards/wardrobe/*.png`) and 14 champagne-gold slot icons (`res://scenes/ui/art/slots/icon_slot_*.png`).
    * Procedural SDF Fun Patterns, `garment_pattern_scale`, and sparkle glints in `anime_toon_uber.gdshader` / `anime_cloth_translucent.gdshader`; **Locked `Option C`** UI in `character_creator.gd` + `wardrobe_restyle_widgets.gd`; per-piece `wardrobe_item_palettes` / `wardrobe_item_styles` JSON round-trip and `wpal_0/1/2` dye pickers verified in `headless_m2_verify.gd`.
    * Wardrobe with wind confirmed working properly by the owner on `2026-12-30` (all M2 asset, clipping, Calm drift `0.00000 mm`, Option C-A 5-pillar zero-clip, 8-Princess `Skin.duplicate()`, JSON v5 round-trip, and dye UI checks pass).
  * **Known Stale Validator Note (Not a Blocker):**
    * `godot --headless --script res://tools/headless_m2_verify.gd` still exits **`1`** on one stale check (`W1-GPU wind sweep jerk/NaN failure on organza (max_jerk=24.03 deg/f)`). Wardrobe with wind is confirmed fine in-engine (`2026-12-30`); the organza wind threshold check itself is stale and needs threshold calibration when touching `headless_m2_verify.gd`.

---

### `[~]` Milestone 3: Canonical 10-Mount Roster, Smooth Animation Rigs, Mounts Configurator & Rider IK *(OPEN — Active Mount Rework In Progress)*
**Goal:** Deliver a playable 60 FPS **Mounts Configurator** (*Royal Stables & High Eyrie*) featuring **10 fixed, high-craft, ultra-smoothly animated mounts** across Terrestrial and Flying divisions (**3 Base Terrestrial**: `Pony`, `Horse`, `Unicorn` + **2 Elite Terrestrial**: `Celestial Kirin`, `Sun-Mane Royal Lion`; **3 Base Flying**: `Griffin`, `Wyvern`, `Pegasus` + **2 Elite Flying**: `Alicorn`, `Sovereign Dragon`), dynamic multi-region color/pattern customization, JSON persistence, and Mounted Princess `IKModifier3D` saddle integration.

> **Milestone Gate Rule:** Milestone 3 remains **OPEN** until all mount checks (`headless_mount_audit.gd --v6-strict` with fresh `G23r` rider envelopes on all 10 mounts, `headless_fit_test.gd` `Gate P6f` mounted-combat clearance, and `asset-step-auditor` [`Gemini Neon X-high`] + Human Gate B/C video sign-offs) pass. The prior hold on mount manes/fur is **lifted** — modular mount mane/fur work is actively underway in Workstream B below.

#### `[x]` Sprint 3.1 — Mount Data Schema, Multi-Zone Shader Extensions & Terrestrial Mounts (`5 Mounts` Base Build)
* **Verified in Project:** All 5 Ground `MountData` `.tres` (`data/mounts/mount_{pony,horse,unicorn,kirin,lion}.tres`), `MountsProfile` JSON persistence (`user://mounts_profile.json`), `WardrobeDB` registration, `anime_toon_uber.gdshader` coat/scale/wing extensions, and `tools/blender_mcp/bootstrap_canonical_mounts.py` Terrestrial pipeline exporting `assets/mounts/ground/mount_*.glb` (`<= 9,000` tris each, 60 Hz 4-clip loops). *(Modular fur/mane upgrades continuing under Sprints 3.5–3.7 below.)*

#### `[x]` Sprint 3.2 — Sky-Wing Flying Mounts (`5 Mounts` Base Build) & `MountAliveModifier3D`
* **Verified in Project:** All 5 Sky `MountData` `.tres` (`data/mounts/mount_{pegasus,griffin,wyvern,alicorn,dragon}.tres`), `assets/mounts/mount_base/mount_winged_base.glb`, `assets/mounts/sky/mount_*.glb`, `scenes/entities/mount_character.tscn` + `scripts/racing/mount_character.gd`, `mount_alive_modifier_3d.gd`, `mount_fur_physics_modifier_3d.gd` (120 Hz Cosserat continuum fur solver), and `tools/headless_mount_audit.gd` (expanded to Gates `G1–G35`). *(Sky visual polish & Gate B/C video sign-offs continuing under Sprints 3.5–3.7 below.)*

#### `[x]` Sprint 3.3 — 3-Tab Mounts Configurator UI (`mounts_configurator.tscn`) & Rider `IKModifier3D` Saddle Stack
* **Verified in Project:** `res://scenes/ui/mounts_configurator.tscn` + `res://scripts/ui/mounts_configurator.gd` shipped in `Style 1 — Refined Royal Glass` with symmetric `[ ← Back ] + [ Royal Persona | Royal Stables ]` top nav, 3 gold-underline sub-tabs (`Mount | Accessories | Armory [Soon]`), unified `Studio ▾` drawer (`Lighting | Wind & Cloth | Graphics`) 1:1 with `Royal Persona`, `4× MSAA` portrait cards (`scenes/ui/art/cards/mount_*.png`), live `RiderSeatedModifier3D` + `TwoBoneIK3D` stirrup/rein stack, and 8-mount multi-height `Skin.duplicate()` verification (`headless_mount_audit.gd`).

#### `[x]` Sprint 3.4 — V6 Hard-Gated Pipeline Tooling, Multi-Angle `60 FPS` `.mp4` Video Harness & Zero-Clipping Gates
* **Verified in Project:** `res://tools/render_mount_cards_and_sheets.gd` (`1080p60` `.mp4` + 16-frame filmstrips + worst-clearance macros + `bench8`), `res://tools/export_rider_envelopes.gd`, and `res://tools/headless_mount_audit.gd` (`G1–G35`, including `G18–G22`, `G23–G28`, and `G35` Sky floor/appendage coherence).

#### `[~]` Sprints 3.5–3.7 — Mount, Mane & Hair Rework (Gates A, B & C)

##### Status: ground mounts (pony, horse, unicorn, kirin; lion is approved and locked)
* 2026-12-30: taken over by Claude. Next: the `G1–G35` findings on horse and unicorn, then the new gaits (Priority 1 below), then Gate B for horse, unicorn and kirin and Gate C for all four.

##### Status: flying mounts (Pegasus, alicorn, griffin, wyvern, dragon)
* 2026-12-30: taken over by Claude. Next: the 7 mm on Pegasus and the rejected griffin, wyvern and dragon (Priority 2 below), then Gate B, then manes and fur, then Gate C.

##### Antigravity's handover notes (2026-12-30, kept for reference)
* **Verified Check Status (2026-12-30):**
  * Princess modular hair (Workstream W2 — `42` modules / `14` archetypes, continuum hair physics & shading) is **`[x]` Complete** (`headless_m1_verify.gd` `EXIT 0`).
  * `godot --headless --script res://tools/headless_mount_audit.gd` (default): `EXIT 0` (`10/10` mounts, `0` errors, `G23–G28: 0 findings`), **with 5 `G23r WARN` stale rider-envelope warnings** on all 5 Sky mounts (`mount_pegasus`, `mount_griffin`, `mount_wyvern`, `mount_alicorn`, `mount_dragon`).
  * `godot --headless --script res://tools/headless_fit_test.gd`: **`EXIT 1`** on `Gate P6f` mounted-combat weapon-vs-wing/body clearance against `mount_pegasus.glb` (mid-rework).
  * Both Workstream A (`docs/handover/mounts_configurator/`) and Workstream B (`docs/handover/w3_mount_fur_and_manes/`) handover packs, approved Gate A/B/C references, `.glb` assets, `rider_envelopes/*.bin`, and runtime scripts are committed to `main` for Claude handover (`2026-12-30`).
* **Workstream A — Mounts Configurator, Ground Gait V7 Rules/Runtime & Sky Division Polish (Thread `d989851d-eeb2-4310-a18a-8a2765a18a3b` — Paused for Claude Handover `2026-12-30`):**
  * **Handover Pack:** `docs/handover/mounts_configurator/` (`RESUME_GUIDE.md`, `sky_neon_xhigh_audit_findings.md`, `references/` containing all 8 approved Gate A v2 sheets + approved Option GB1/DM1/Style A/H2/Coat Pattern/Pegasus wing refs, `plans/`, and `scripts/measure_ground_{gaits,bones}.gd`).
  * **Human Approvals Per Mount (Gates A, B, C):**
    | Mount | Gate A (Refs) | Gate B (Model Video) | Gate C (Anim Video) | Notes |
    | :--- | :---: | :---: | :---: | :--- |
    | `mount_lion` | **Approved** | **Approved** | **Approved** | **EXEMPT & LOCKED** (do not modify without user approval; delta list in `RESUME_GUIDE.md` §3). |
    | `mount_pony` | **Approved** | **Approved** | Pending (V7 redo) | Must redo gaits under V7 `G36–G38` rules before Gate C presentation. |
    | `mount_horse` | **Approved** | Pending (`f28cf28a` FM2) | Pending (V7 redo) | Must redo gaits under V7 `G36–G38` rules before Gate C presentation. |
    | `mount_unicorn` | **Approved** | Pending (`f28cf28a` FM2) | Pending (V7 redo) | Must redo gaits under V7 `G36–G38` rules before Gate C presentation. |
    | `mount_kirin` | **Approved** | Pending (`f28cf28a` FM2) | Pending (V7 redo) | Must redo gaits under V7 `G36–G38` rules before Gate C presentation. |
    | `mount_pegasus` | **Approved** | Pending | Pending | `G1–G35` `0` errors; `Gate P6d` `-7 mm`; fresh videos + audit pending. |
    | `mount_alicorn` | **Approved** | Pending | Pending | `G1–G35` `0` errors; fresh videos + audit pending. |
    | `mount_griffin` | **Approved** (+ GB1) | Pending (Rejected) | Pending | `G1–G35` `0` errors; visually rejected by Neon XHigh auditor. |
    | `mount_wyvern` | **Approved** (+ DM1) | Pending (Rejected) | Pending | `G1–G35` `0` errors; visually rejected by Neon XHigh auditor. |
    | `mount_dragon` | **Approved** (+ DM1) | Pending (Rejected) | Pending | `G1–G35` `0` errors; visually rejected by Neon XHigh auditor. |
  * **Done:**
    1. All 5 Sky mounts (`mount_pegasus`, `mount_alicorn`, `mount_griffin`, `mount_wyvern`, `mount_dragon`) achieved `0` errors on Blender `--verify-all` (`--only` filter fixed in `bootstrap_canonical_mounts.py`) and Godot `--v6-strict` (`G1–G35`, `G18–G22`), with fresh `rider_envelopes/*.bin` exported.
    2. Rendered 30 `1080p60` videos + filmstrips for Wyvern, Griffin, and Dragon and ran cold-context `Gemini Neon (XHigh)` `asset-step-auditor`s (full verbatim verdicts saved to `docs/handover/mounts_configurator/sky_neon_xhigh_audit_findings.md`).
    3. Implemented Ground Gait V7 rules in `AGENTS.md` (§3.7) and `.agents/plugins/princess-studio/agents/asset-step-auditor.md`.
    4. Implemented & live-tested `G25` (`<= 1.5 mm` planted feet, `<= 20.0 mm` `Pelvis` breathing), `G36` (scaled `[15..25] cm` hips, `8°–15°` trunk tilt, spine/scapula/neck motion), `G37` (anti-slide `<= 10%` slow / `<= 25%` fast / `<= 35%` pony + stride-proportional playback), `G38` (rider hip/knee absorption + `<= 5.0°` head pitch), and explicit `mount_lion` exemption in `tools/headless_mount_audit.gd` (`mount_lion` passes `0` errors; old `mount_horse` caught cleanly).
    5. Implemented stride-length runtime playback (`_measure_ground_gait_stride_speeds()` + `update_motion_visuals()`) and rider hip/knee heave absorption + world-space vestibulo-ocular head horizon stabilization (`<= 5.0°`) in `scripts/racing/mount_character.gd` (`--check-only` EXIT 0, preserving all `f28cf28a` W3 guardrails).
    6. Measured exact Ground baseline (`back_h`, leg links, old excursion/slide) and `mount_lion` delta list (`RESUME_GUIDE.md` §§2–3).
  * **Open Failures:**
    1. **Ground `G36–G38` (Expected — old stiff-pelvis gaits not yet re-authored):** `mount_pony` (hips `1.0 cm`, trunk `2.0°`, slide `72.2%`), `mount_horse` (`0.0 cm`, `1.2°`, `77.0%`), `mount_unicorn` (`1.7 cm`, `1.9°`, `73.9%`), `mount_kirin` (`1.7 cm`, `1.9°`, `80.8%`).
    2. **`mount_pegasus` `Gate P6d` (`headless_fit_test.gd`):** `WingElbow |x| = 0.293 m < 0.300 m` on frame 5 (`7 mm` short; fix: raise Pegasus `anim_move_fast` `WingShoulder` `_rz_f0` `15.0 -> 19.0`, `ry = 6.0 - 34.0*w0`).
    3. **Sky Visual Auditor Rejections (`REJECTED_ITERATE` — see `sky_neon_xhigh_audit_findings.md`):**
       - `mount_wyvern`: floating dorsal saddle gap, loose girth/breastplate, missing ribcage plagiopatagium, wing-through-rider on downstroke/roar, basic cone snout/horns, neck UV cream band, dangling flight legs.
       - `mount_griffin`: detached wing roots, narrow ribbon wings clipping rider, featureless cone head/no feathered ruff, floating tack/reins, flank tear, dangling flight legs.
       - `mount_dragon`: missing ribcage plagiopatagium + rest origami self-intersection + dive/hover wing-through-rider, floating muzzle gold wire & zig-zag breastplate, pancake saddle, flat sticker eyes/balloon head without tongue/gums/ventral scutes, asymmetric bare tail hook.
  * **Next Steps (In Exact Priority Order):**
    1. **Priority 1 — Ground Gait V7 Authoring:** Add `--upgrade-ground-gaits-v7` (`upgrade_ground_gaits_v7_inplace`) to `tools/blender_mcp/bootstrap_canonical_mounts.py` for `mount_pony`, `mount_horse`, `mount_unicorn`, `mount_kirin` (NEVER `mount_lion`; set `fps=60` before glTF import; preserve all `Alt FM2` meshes & `anim_signature`; exact barycentric body-following torso weights on `Mount_Tack` so `G20 <= 3 mm` & `G24 = 0` under full `14–22 cm` heave / `11.6°` pitch; analytic sagittal foreleg/hindleg IK with flat `Z=0` stance & `G32c`-safe swing). Validate `0` errors on `G1–G38` & `Gate P6g`, render `1080p60` Gate C videos + 16f filmstrips + macros, earn cold-context `asset-step-auditor` sign-off (`Claude Opus 5.6` max effort), and present to user with the `mount_lion` delta list asking before modifying `mount_lion`.
    2. **Priority 2 — Sky Division Visual Remediation:** Apply `mount_pegasus` `7 mm` `Gate P6d` fix + fix all visual defects in `sky_neon_xhigh_audit_findings.md` on `mount_wyvern`, `mount_griffin`, `mount_dragon` (and wing feather polish on `mount_pegasus`/`mount_alicorn`), pass `G1–G35` + `headless_fit_test.gd`, render full Gate B + Gate C `1080p60` videos + filmstrips + macros, and earn cold-context `asset-step-auditor` sign-off before Human Gate B/C review.
  * **Commands Used:**
    - Blender verify: `& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python-exit-code 1 --python tools/blender_mcp/bootstrap_canonical_mounts.py -- --verify-all --only=mount_pony,mount_horse,mount_unicorn,mount_kirin`
    - Godot import + envelopes + audit: `godot --headless --import; godot --headless --script res://tools/export_rider_envelopes.gd -- --mount=<ids>; godot --headless --script res://tools/headless_mount_audit.gd -- --v6-strict --dump-hits --mount=<ids>`
    - Mounted combat / rider check: `godot --headless --script res://tools/headless_fit_test.gd`
    - Ground gait diagnostic: `godot --headless --script res://docs/handover/mounts_configurator/scripts/measure_ground_gaits.gd`
    - `1080p60` videos + macros: `godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=video-anims --with-rider=true --mount=<ids> --out-dir=test_output/ground_v7_videos` (and `--mode=macros` / `--mode=video-models`)
* **Workstream B — Modular Mount Fur, Manes, Collars, Fetlocks & 120 Hz Cosserat Fur Physics (Thread `f28cf28a-9440-483d-b469-d550405bac52` — Paused for Claude Handover `2026-12-30`):**
  * **Handover Pack:** `docs/handover/w3_mount_fur_and_manes/` (`README.md`, `garment_cloth_and_hair_fur_mane_reanalysis_plan.md`, `w3_gate_a_real_world_biomechanics_dossier.md`, `w1_w2_complete_and_w3_gate_a_references.md`, `w3_gate_{b,c}_mount_lion_*.md`, `w3_pony_gate_b_and_ground_trio_gate_a_review.md`, `stage_and_compose_all_w3_proofs.py`, `gate_a_approved/` with all 9 human-approved W3 Gate A sheets, and `approved_benchmarks_and_baselines/` with pre-FM2 baselines + approved Lion Gate B/C & Pony Gate B renders/videos).
  * **Human Approvals Per Mount (Workstream B Fur/Mane Gates A, B, C):**
    | Mount | W3 Gate A (Fur/Mane Refs) | W3 Gate B (Fur/Mane Model Video) | W3 Gate C (Fur/Mane Anim & Physics Video) | Approved Handover Reference / Benchmark Files (`docs/handover/w3_mount_fur_and_manes/`) |
    | :--- | :---: | :---: | :---: | :--- |
    | `mount_lion` | **Approved** | **Approved** | **Approved** | `gate_a_approved/w3_gate_a_sheet3_lion_turnaround_v2_edit2_1798107449159.jpg`, `Sheet A4 Rev 2`, `Sheet A5`; `approved_benchmarks_and_baselines/w3_gate_{b,c}_mount_lion_*.png` (**LOCKED — do not alter without owner permission**). |
    | `mount_pony` | **Approved** | **Approved** | Pending (waits on V7 gaits) | `gate_a_approved/w3_gate_a_sheet1_pony_turnaround_v2_rev_1798107541129.jpg`, `Sheet A4 Rev 2`, `Sheet A5`; `approved_benchmarks_and_baselines/w3_gate_b_mount_pony_*` (`.mp4` + macros + before/after). |
    | `mount_horse` | **Approved** | Pending (Round 3 fix + audit) | Pending (waits on Gate B + V7 gaits) | `gate_a_approved/w3_gate_a_sheet6_horse_turnaround_v4.png`, `w3_gate_a_sheet9_ground_trio_keyframes_v2.png`; baseline in `approved_benchmarks_and_baselines/mount_horse_before.png`. |
    | `mount_unicorn` | **Approved** | Pending (Round 3 fix + audit) | Pending (waits on Gate B + V7 gaits) | `gate_a_approved/w3_gate_a_sheet7_unicorn_turnaround_v3_1798617040716.jpg`, `w3_gate_a_sheet9_ground_trio_keyframes_v2.png`; baseline in `approved_benchmarks_and_baselines/mount_unicorn_before.png`. |
    | `mount_kirin` | **Approved** | Pending (Round 3 re-capture + audit) | Pending (waits on Gate B + V7 gaits) | `gate_a_approved/w3_gate_a_sheet8_kirin_turnaround_v3_1798617133260.jpg`, `w3_gate_a_sheet9_ground_trio_keyframes_v2.png`; baseline in `approved_benchmarks_and_baselines/mount_kirin_before.png`. |
    | `mount_alicorn` | **Approved** | Not started (waits on Sky base lock) | Not started | `gate_a_approved/w3_gate_a_sheet2_alicorn_turnaround_v2_1798107218690.jpg`, `Sheet A4 Rev 2`, `Sheet A5`; baseline in `approved_benchmarks_and_baselines/baseline_mount_alicorn_placeholder_mane.png`. |
    | `mount_pegasus` | Not started | Not started | Not started | Start W3 Gate A fur/mane turnaround sheet only after Workstream A Sky base rig & wings pass Gate B. |
    | `mount_griffin` | Not started | Not started | Not started | Start W3 Gate A feathered ruff/tail tuft sheet only after Workstream A Sky base rig & wings pass Gate B. |
    | `mount_wyvern` | Not started | Not started | Not started | Start W3 Gate A dorsal crest/frill sheet only after Workstream A Sky base rig & wings pass Gate B. |
    | `mount_dragon` | Not started | Not started | Not started | Start W3 Gate A imperial whiskers/mane/tail plume sheet only after Workstream A Sky base rig & wings pass Gate B. |
  * **Done:**
    1. **Workstreams W1 & W2 Complete:** Re-verified W1 14-slot garment/cloth stack + finalized W2 Princess modular hair (`Alt HR2` — `scripts/character/anime_hair_physics_modifier.gd` & `scripts/character/aerodynamic_physics_controller.gd`; `headless_m1_verify.gd` `EXIT 0`).
    2. **`mount_lion` (`Sun-Mane Royal Lion`) — Complete (`Gates A, B, C` Approved):** Multi-shell 3-tier `360°` crown/cheek-to-shoulder mantle/brisket mane + 3-lock flame tail tuft (`8,699` tris, `84` bones, `22` springs, `0` `G1–G35` errors, exempt from `G36–G38`).
    3. **`mount_pony` (`Royal Pony`) — `Gates A & B` Approved + Round 2 Physics/Tack Polish (`0` `G1–G35` errors):** Tripo-seeded symmetric quad forelock, scalloped crest mane, sternal chest ruff, full tail plume & feathered fetlocks (`assets/mounts/mount_base/raw_seed/tripo_v6_pony_*.glb` -> `assets/mounts/ground/mount_pony.glb`, `8,958` tris, `70` bones, `14` springs), linear `mount_pony_mane_detail.png`, 3D-welded stirrup-leather bow (`0` stirrup loop detachment), and poll/nape barycentric crownpiece skinning.
    4. **Ground Trio (`mount_horse`, `mount_unicorn`, `mount_kirin`) — `Gate A` Approved + Round 3 `Alt FM2` Upgrade:** Authored `Alt FM2` layered anime lock manes, species-distinct chest collars/scale ruffs, feathered fetlocks, sculpted tail plumes, keratin hoof wall/coronet shading (`is_accent_gold` gated by `palette_mask_tex.gb > 0.35` in `shaders/anime_toon_uber.gdshader`, `verify_shaders.gd` `24/24 PASS`), linear `assets/mounts/masks/mount_{horse,unicorn,kirin}_mane_detail.png` masks, `data/mounts/mount_{pony,horse,kirin}.tres` palettes, `scenes/ui/art/cards/mount_{lion,pony,horse,unicorn,kirin}.png` cards, and `assets/mounts/rider_envelopes/mount_{pony,horse,unicorn,kirin}_rider_env.bin`. All 5 Ground mounts stay strictly `<= 9,000` tris (`lion 8,699`, `pony 8,958`, `horse 8,936`, `unicorn 8,960`, `kirin 8,956`), and `mount_kirin` passes `G1–G35` with **`0` errors**.
    5. **120 Hz Cosserat Fur Physics & Capture Harness (`sprint-reviewer` Blockers Resolved):** Fixed `scripts/racing/mount_fur_physics_modifier_3d.gd` (parent-local outward normal precomputation, per-particle `_last_contact_nrm = Vector3.ZERO`, exact `zeta = 0.66..0.74` viscous damping, LOD1 reset/re-anchor), `scripts/racing/mount_character.gd` (`> 22.0 m` fur LOD1 distance gate, `suppress_rig_jump_y` detach reset, `_jump_bascule_modifier`, zero-alloc `_rein_array_mesh` buffers, natural dressage `KneePole`, `iris_radius_scale`), and `tools/render_mount_cards_and_sheets.gd` (`RenderingServer.force_draw(false)` preventing minimized-window `SubViewport` frame freeze + retaining `MountJumpBasculeModifier3D` in `video-anims`).
  * **Open Failures (Diagnosed via `headless_mount_audit.gd --v6-strict --dump-hits`):**
    1. **`mount_horse` (`2` `G1–G35` findings):**
       - `G24 FAIL` (`anim_move_slow@f1`, `body_all_limbs=4`): lower heart-girth triangles `tri#1956, #1958, #1959` at `@bl=(+0.173,+0.264,+0.895)` graze the swinging `FrontThigh_R` armpit. *Fix:* shift lower heart-girth vertices slightly aft (`-Y`) + spine-radially outward as a coherent smooth ribbon and re-project pure torso (`Spine`/`Chest`) barycentric weights (`0` `FrontThigh` bleed).
       - `G29b FAIL` (`38.1 mm > 32.0 mm @bl=(0.000,+1.526,+1.863)`): caused by step `(4)` in `tools/blender_mcp/rig_accessory_chain.py` lifting the entire welded cranial bridle tube by `+5.5 mm`. *Fix:* remove the rigid `+5.5 mm` lift on the forehead jewel/browband and restrict step `(5)` poll weight transfer strictly behind `Head` (`y < p_hd.y - 0.05`).
    2. **`mount_unicorn` (`6` `G1–G35` findings):**
       - `G18 FAIL` (`Mount_Body` `28 > 12` open boundary edges), `G33a FAIL` (`dot = -1.00 < -0.90 @bl=(+0.133,-0.076,+0.273)`), and `G33b FAIL` (`ratio = 2.32x > 2.25 @bl=(+0.151,+0.009,+0.424)`): a 7-edge medial UV-seam slit per fore-pastern (`x ~ +-0.158, y ~ 0.26..0.35, z ~ 0.05..0.26`) unzipped when `bm_u33` smoothed unwelded `BMVert.link_edges`, combined with a hard `z = 0.235` `FrontThigh` weight cutoff. *Fix:* re-seed clean V6 watertight `Mount_Body` onto `mount_unicorn` (via `bootstrap_canonical_mounts.py --only=mount_unicorn --skip-bases --skip-shared-atlases --skip-ilm` before `--upgrade-mount-fm2`) or weld-by-position across the 7-edge UV-seam slit while preserving UVs and smooth `FrontShin`/`FrontHoof` weights continuously above `z > 0.12`.
       - `G24 FAIL` (`anim_move_slow@f2`, `body_all_limbs=4`, tack `tri#1948, #1950, #1951` at `@bl=(+0.170,-0.107,+0.927)`): same lower heart-girth armpit graze as `mount_horse` above.
       - `G29b FAIL` (`35.0 mm > 32.0 mm @bl=(+0.000,+1.030,+1.759)`): same step `(4)` cranial bridle lift fix as `mount_horse` above.
       - `G34 FAIL` (`Mount_Tack` `83 > 78` open boundary edges): Blender float64 `78/78` rounded to `83` in Godot float32 on the forehead V-diadem centerpiece gem (`|x| < 0.03, y > 0.98, z > 1.74`). *Fix:* snap `< 2.8 mm` split gem facets on that centerpiece (`open_edges` drops to `65 <= 78`).
    3. **Ground Dynamic-Gait Gates `G36–G38` (`49` findings across `pony [12]`, `horse [13]`, `unicorn [13]`, `kirin [11]`; `lion` exempt):** Owned by Workstream A Priority 1 (`--upgrade-ground-gaits-v7`). Do **not** render final Gate C animation approval packages for `pony`/`horse`/`unicorn`/`kirin` until both `G1–G35` and `G36–G38` are `0` errors.
  * **Next Steps (In Exact Priority Order):**
    1. **Fix `mount_horse` (`2`) & `mount_unicorn` (`6`) `G1–G35` Findings:** Apply the deterministic fixes above in `tools/blender_mcp/rig_accessory_chain.py`, re-run `--upgrade-mount-fm2 --mount=mount_horse,mount_unicorn`, re-import & re-export `rider_envelopes`, and verify `0` `G1–G35` findings across `mount_lion,mount_pony,mount_horse,mount_unicorn,mount_kirin`.
    2. **Ground Trio (`mount_horse`, `mount_unicorn`, `mount_kirin`) Gate B Re-Capture & Cold-Context Audit:** Render fresh `cards`, `video-models` (`1080p60` `.mp4` + 16f filmstrips + macros), and `bench8` (`< 16.6 ms`), compose Before-vs-After sheets via `docs/handover/w3_mount_fur_and_manes/stage_and_compose_all_w3_proofs.py`, earn cold-context `asset-step-auditor` & `sprint-reviewer` (`Claude Opus 5.6` max effort) `APPROVED`, and STOP for **Human Gate B Review**.
    3. **Ground Quartet (`mount_pony`, `mount_horse`, `mount_unicorn`, `mount_kirin`) Gate C Videos (After Workstream A V7 Gaits Pass `G36–G38`):** Once `G1–G38` are `0` errors (ensuring V7 dynamic-gait re-export preserves all `Alt FM2` meshes, spring chains, and `Mount_Tack` barycentric weights), render `video-anims` (bare & with rider) + `video-fur-physics` (`1080p60`), run `asset-step-auditor`, and STOP for **Human Gate C Review**.
    4. **Sky Division `Alt FM2` Fur/Manes (After Workstream A Sky Base Rigs Pass Gate B):** Execute `mount_alicorn` Gate B -> Gate C using its already-approved `Sheet A2 Rev 2`, then run Gate A -> Gate B -> Gate C for `mount_pegasus`, `mount_griffin`, `mount_wyvern`, and `mount_dragon`.
  * **Commands Used:**
    - Blender `Alt FM2` build: `& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python-exit-code 1 --python tools/blender_mcp/rig_accessory_chain.py -- --upgrade-mount-fm2 --mount=mount_pony,mount_horse,mount_unicorn,mount_kirin`
    - Headless import, shader check, rider envelopes & strict audit: `godot --headless --import; godot --headless --script res://tools/verify_shaders.gd; godot --headless --script res://tools/export_rider_envelopes.gd -- --mount=mount_pony,mount_horse,mount_unicorn,mount_kirin; godot --headless --script res://tools/headless_mount_audit.gd -- --filter=mount_lion,mount_pony,mount_horse,mount_unicorn,mount_kirin --v6-strict --dump-hits`
    - Vulkan cards, Gate B `1080p60` model videos & 8-mount frame-budget benchmark: `godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=cards --mount=mount_horse,mount_unicorn,mount_kirin; godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=video-models --mount=mount_horse,mount_unicorn,mount_kirin --out-dir=test_output/w3_ground_capture; godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=bench8`
    - Vulkan Gate C `1080p60` animation & 120 Hz fur-physics videos: `godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=video-anims --with-rider=false --mount=<ids> --out-dir=test_output/w3_ground_capture; godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=video-anims --with-rider=true --mount=<ids> --out-dir=test_output/w3_ground_capture; godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=video-fur-physics --mount=<ids> --out-dir=test_output/w3_ground_capture`
    - Stage & compose Before-vs-After / Gate C proof sheets: `python docs/handover/w3_mount_fur_and_manes/stage_and_compose_all_w3_proofs.py --capture-dir test_output/w3_ground_capture --out-dir test_output/w3_staged_proofs`

---

## `[x]` Royal Proving Grounds — Cross-Milestone Playable Sandbox & Feature Ownership Map
**Scene & Entry Point:** `res://scenes/tracks/royal_proving_grounds.tscn` (`scripts/racing/royal_proving_grounds.gd`), launched directly from **Main Menu Blade #2 (`Royal Proving Grounds`)** or `--start-training`.  
**Verified Automated Checks (2026-12-30):**
* `godot --headless --script res://tools/headless_proving_grounds_verify.gd` -> **`EXIT 0`** (`T1–T8`, `Gates R11–R12`, `M1`, `F1`, `V12 Gates W1/A1/L1/H1/F2/C1`).
* `godot --headless --script res://tools/headless_road_and_path_audit.gd` -> **`EXIT 0`** (`Gates R1–R10` & `R13`: zero curb overflow, bridge/portal collinearity, UV Jacobian/POM-free roads, stone luminance harmony, 7-lane Jolt terrain clearance, canopy mask, crystal water, watertight props, `374` cached Jolt prop colliders, `2480 m` Alpine Cathedral Horizon & boundary containment).

Each Proving Grounds system belongs to its corresponding roadmap milestone (reusable across Track G1, the 3D Royal Hub, and Sky-Wing Regatta Tracks S1–S3):

| Proving Grounds Feature (Verified in Project) | Primary Code / Scene / Assets | Belongs To Milestone | Still Remaining in That Milestone |
| :--- | :--- | :--- | :--- |
| Polymorphic `RacerEntity`, `LocomotionController`, `GroundLocomotionController` (3-tier Drift-Gallop, jump ramps, water ford), `MountHandlingProfile`, `RacerChaseCamera3D`, `RoyalInputBindings`, `WindManager` | `scenes/entities/racer_entity.tscn`, `scripts/racing/{racer_entity,ground_locomotion_controller,mount_handling_profile,racer_chase_camera_3d,royal_input_bindings}.gd`, `scripts/autoloads/wind_manager.gd` | **Milestone 4** (Sprint 4.1) | Race start/countdown, rival bump/rubber-band integration, Track G1 race tuning |
| Sculpted Fantasy English Countryside `.glb` kit (`34` `.glb` props), `TrackKitBuilder`, `TrackSplineRibbon3D` (>650 m Figure-8), `TrackJumpRamp3D`, `TrackSpeedArch3D`, Meadowbrook Courtyard & Stone Arch Bridge, Tudor Hamlet, `TrackWaterfallCascade3D`, Option W2 crystal brook water, Poly Haven meadows & Ghibli groves, octahedral distant-forest impostors, `StylizedGaussianCloudField3D`, Alpine Cathedral Horizon + `WorldBoundaryWindGuard3D`, Pro-Mist/bokeh optical profiles, `R1–R13` QA gates, `TrainingGroundHud` (Feel & Stage Lab + ESC overlay) | `assets/tracks/{kit,textures,impostors}/`, `scripts/racing/{track_kit_builder,track_spline_ribbon_3d,track_jump_ramp_3d,track_speed_arch_3d,track_waterfall_cascade_3d,stylized_gaussian_cloud_field_3d,world_boundary_wind_guard}.gd`, `scripts/ui/training_ground_hud.gd` | **Milestone 4** (Sprint 4.2) | Dedicated 3-act **Track G1 (*Meadowbrook Royal Chase*)** race scene, `RaceDirector` `RaceDomain` gating & `Curve3D` progress, In-Race 1P/2P Race HUD |
| `PrincessCombatController` (mounted & dismounted), `WeaponData`, 3 wooden practice weapons (`wooden_sword`, `wooden_lance`, `wooden_bow` + quiver & `BluntPracticeArrow3D`), Tier 0/1/2 Hold-to-Charge LMB/RMB attacks, Option A1–A3 converged bow aiming (+ 3D parabolic arc), Option L1–L3 hard/soft melee target lock, `PrincessAnimationController` combat/locomotion animations, 8 `TrainingDummyTarget3D` (Scarecrow Knights), 3 `ArcheryBullseyeTarget3D`, `DynamicPatrolDummy3D` (Clockwork Knights), `AerialSkyTargetDrone3D` | `scripts/combat/*.gd`, `scripts/character/princess_animation_controller.gd`, `data/weapons/*.tres`, `assets/weapons/*.glb`, `assets/mobs_and_obstacles/*.glb` | **Milestone 5** (Sprints 5.1–5.2) | 5 final tournament weapons (incl. War-Fan/Parasol block & Whip/Mace/Wand classes), Weapon Clash, Dual-HP gauges (*Tumble* / *Winded* & recovery), stuffed target Prince |
| `OnFootExplorerController` (`walk/run/sprint/dodge-roll/jump`, proximity prompts, zero-allocation live handoff across all 10 mounts & safe dismount), `PrincessFootLocomotionModifier3D`, 10 live `PaddockMountStation3D` stalls (5 Ground in Courtyard Pavilion + 5 Sky on `+22 m` High Eyrie Colonnade Rotunda), NE Courtyard Golden Thermal Sky-Lift | `scenes/entities/player_explorer.tscn`, `scripts/character/{on_foot_explorer_controller,princess_foot_locomotion_modifier}.gd`, `scenes/tracks/kit/paddock_mount_station.tscn`, `scripts/racing/paddock_mount_station_3d.gd` | **Milestone 8** (Sprints 8.1–8.2) | Dedicated `scenes/hub/` 3D Royal Hub courtyard, Dressmaker Boutique, Armory, Trophy Pavilion, two-division Championship Cup Board, Stables/Eyrie progression locks |
| `AerialLocomotionController` (120 Hz energy flight, cliff leap/takeoff, Option F1/F2/F3 flight modes, Air-Brake Sky-Drifts, Skim Rush, inward aerodynamic banking, solid aerial Jolt collisions, Wind-Road Assist, flare landing), `WingClearanceModifier3D`, `WingtipWakeRibbon3D`, `FlightCamera3D`, 8 `WindBellRing3D` hoops, `ThermalUpdraftColumn3D`, sky Wind-Road ribbons | `scripts/racing/{aerial_locomotion_controller,wing_clearance_modifier_3d,wingtip_wake_ribbon_3d,flight_camera_3d,wind_bell_ring_3d,thermal_updraft_column_3d}.gd`, `scenes/tracks/kit/{wind_bell_ring,thermal_updraft_column}.tscn` | **Milestone 9** (Sprint 9.2) | Economy (Ribbons/Star Oats), Royal Wing License, `headless_flight_test.gd` 8-flyer soak, Flying Mount combat attacks, mid-air anti-DNF recovery, Sky audio juice, Human Taste Gate 2 |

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
