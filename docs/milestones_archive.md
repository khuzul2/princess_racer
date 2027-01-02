# Finished Work: How It Was Built

History, moved out of `implementation-plan.md` on 2026-12-30. Read a section only when you change that part of the game. Numbers and check results are from the time of writing; the current state is in the plan.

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
  * **Validator note, settled on `2026-12-30`:** the organza limit in `headless_m2_verify.gd` is now `26.0`, and the check exits `0`. It must not be raised again to hide a failure.

---

### `[x]` Milestone 3, first part: Sprints 3.1–3.4

#### `[x]` Sprint 3.1 — Mount Data Schema, Multi-Zone Shader Extensions & Terrestrial Mounts (`5 Mounts` Base Build)
* **Verified in Project:** All 5 Ground `MountData` `.tres` (`data/mounts/mount_{pony,horse,unicorn,kirin,lion}.tres`), `MountsProfile` JSON persistence (`user://mounts_profile.json`), `WardrobeDB` registration, `anime_toon_uber.gdshader` coat/scale/wing extensions, and `tools/blender_mcp/bootstrap_canonical_mounts.py` Terrestrial pipeline exporting `assets/mounts/ground/mount_*.glb` (`<= 9,000` tris each, 60 Hz 4-clip loops). *(Modular fur/mane upgrades continuing under Sprints 3.5–3.7 below.)*

#### `[x]` Sprint 3.2 — Sky-Wing Flying Mounts (`5 Mounts` Base Build) & `MountAliveModifier3D`
* **Verified in Project:** All 5 Sky `MountData` `.tres` (`data/mounts/mount_{pegasus,griffin,wyvern,alicorn,dragon}.tres`), `assets/mounts/mount_base/mount_winged_base.glb`, `assets/mounts/sky/mount_*.glb`, `scenes/entities/mount_character.tscn` + `scripts/racing/mount_character.gd`, `mount_alive_modifier_3d.gd`, `mount_fur_physics_modifier_3d.gd` (120 Hz Cosserat continuum fur solver), and `tools/headless_mount_audit.gd` (expanded to Gates `G1–G35`). *(Sky visual polish & Gate B/C video sign-offs continuing under Sprints 3.5–3.7 below.)*

#### `[x]` Sprint 3.3 — 3-Tab Mounts Configurator UI (`mounts_configurator.tscn`) & Rider `IKModifier3D` Saddle Stack
* **Verified in Project:** `res://scenes/ui/mounts_configurator.tscn` + `res://scripts/ui/mounts_configurator.gd` shipped in `Style 1 — Refined Royal Glass` with symmetric `[ ← Back ] + [ Royal Persona | Royal Stables ]` top nav, 3 gold-underline sub-tabs (`Mount | Accessories | Armory [Soon]`), unified `Studio ▾` drawer (`Lighting | Wind & Cloth | Graphics`) 1:1 with `Royal Persona`, `4× MSAA` portrait cards (`scenes/ui/art/cards/mount_*.png`), live `RiderSeatedModifier3D` + `TwoBoneIK3D` stirrup/rein stack, and 8-mount multi-height `Skin.duplicate()` verification (`headless_mount_audit.gd`).

#### `[x]` Sprint 3.4 — V6 Hard-Gated Pipeline Tooling, Multi-Angle `60 FPS` `.mp4` Video Harness & Zero-Clipping Gates
* **Verified in Project:** `res://tools/render_mount_cards_and_sheets.gd` (`1080p60` `.mp4` + 16-frame filmstrips + worst-clearance macros + `bench8`), `res://tools/export_rider_envelopes.gd`, and `res://tools/headless_mount_audit.gd` (`G1–G35`, including `G18–G22`, `G23–G28`, and `G35` Sky floor/appendage coherence).

#### `[x]` Sprint 3.5, ground mounts: pony, horse, unicorn and kirin built new *(Gates B and C approved 2027-01-01)*
* **Built by Claude on 2026-12-31:** new bodies, coats, hair and tack after the approved sheets, and new joints, weights and gaits. The pony was built new on the owner's wish. The rider sits in the saddle with the boots in the stirrups and holds the reins. When nobody rides, the reins lie on the saddle as on the sheets (`mount_resting_reins.gd`).
* **How they are built:** `tools/blender_mcp/build_ground_mounts.py -- --mount=<id>` with its `ground_*.py` helpers. `bootstrap_canonical_mounts.py` leaves these four alone unless `--only` names them. `mount_base.glb` is a copy of the horse.
* **Jump and blows:** a jump in the race follows the real flight (`follow_leap()` in `mount_character.gd`). Blows from the saddle count from the saddle (`princess_combat_controller.gd`).
* **Saved colours:** "Save & equip" stores all colours of a mount, so a new model would wear those of the old one. The line `"palette": 2` in `default_config` sets aside what was saved before (`mounts_profile.gd`). Raise the number when a mount gets new paint.
* **Rider's clothes, on all ten mounts:** the shaders' envelope around the saddle no longer opens trousers, a tucked blouse and a fitted vest in the gallop.
* **Reviews:** Neon X-high, 72 findings. Audit by Opus 5.6 at max effort, no blocker, 13 findings. All checked, what was right is fixed.

#### `[x]` Sprint 3.5, lion built new, and the speed burst of the ground mounts *(Gates B and C approved 2027-01-01)*
* **Built by Claude on 2027-01-01** after sheets 3, 4 and 5, because the owner found him worse than the other four: new body, coat, mane, tack, joints, weights and gaits. Same script as the others, with the `ground_lion*.py` helpers. 8,865 triangles, 88 bones.
* **Coat and mane:** light and strokes are read from the approved sheet itself (`ground_drawing.py`). The mane hangs in one piece, and the wind of the gallop runs through its loose ends in the shader (`mane_flow.gdshaderinc`), clear of the rider's face and hands.
* **Leap:** a jump of his own in `mount_feline_leap.gd`, and a pounce as his signature movement.
* **Speed burst (Shift in the Proving Grounds), all ground mounts:** `mount_surge.gd` decides what is played. The lion leaps out of the gallop and gallops on, the others gallop on. The clip `anim_signature` is made for a standing mount, so at full speed it made them slide along the road on their hind legs.
* **Reviews:** Neon X-high, four code reviews with 42 findings and four look reviews. Audit by Opus 5.6 at max effort: approved, no blocker, 4 minor findings. All checked, what was right is fixed.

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
