# Implementation Plan — Princess Combat Racer

## Roadmap Overview
* **Wave 0 (Autonomous Canonical Asset Bootstrap):** Milestone 0 (Sprints 0.1–0.2) — Unblocks all downstream character, shader, hair, and wardrobe sprints with zero human-in-the-loop modeling gaps.
* **Wave 1 (Character & Wardrobe Foundation):** Milestones 1–3 (Sprints 1.1–3.2) — Godot 4.6 scaffold, Anime Toon Uber-Shader, Character Creator, Modular Hair & Wardrobe, Mount Rig & Mounted IK.
* **Wave 2 (Track 1 Racing & Mounted Combat Slice):** Milestones 4–7 (Sprints 4.1–7.2) — Track 1 (*Fantasy English Countryside* greybox → art pass), Dual-HP Combat, Stuffed Dummies → Real Mobs, 7 Rival AI Racers, and Prince Snatch Climax.
* **Wave 3 (3D Royal Hub, Economy & Polish):** Milestones 8–9 (Sprints 8.1–9.2) — 3D Royal Hub, Boutique/Stables, Prince Boons, Alicorn tier, Audio & Juice.
* **Wave 4 (Multi-Track Cup Expansion & Release):** Milestones 10–11 (Sprints 10.1–11.2) — Tracks 2–4 (*Ironcrest*, *Nimbus Skyway*, *Warlock's Descent*), Shader Baker pre-compilation, 8-racer 60 FPS soak & release packaging.

---

## Wave 0: Autonomous Canonical Asset Bootstrap

### Milestone 0: Canonical Base Princess Rig & UV Mask Pipeline
**Goal:** Deterministically construct `base_princess.glb` (`~14k–16k quads`, `99-bone Frozen Master Skeleton`, `19 BlendShapes`) and bake its 3 pixel-aligned canonical UV masks (`tex_face_sdf.png`, `tex_face_makeup_rgba.png`, `tex_body_zones_mask.png`) before Milestone 1 begins.

#### Sprint 0.1 — Deterministic Base Princess Bootstrap (`base_princess.glb`)
* **Deliverables:**
  * Stage open-licensed CC0 / VRM 1.0 neutral A-pose anime humanoid seed at `assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm`.
  * Author `tools/blender_mcp/bootstrap_canonical_princess.py` to normalize the 55 VRM 1.0 humanoid bones, inject the 44 Canonical Cloth Cage bones (8 radial split-skirt chains + 3 cape chains = **99 bones**), author socket markers (`HairRoot`, `HeadpieceSocket`, `WeaponGrip_R/L`, `BackHolster`, `PelvisSaddleAnchor`), generate all **19 BlendShapes** (`7 Body + 4 Face + 6 Eye + 2 Height`) with the **Cranium Seam Lock**, bake tangent-smoothed outline vertex colors, and export `base_princess_cage.blend` + `base_princess.glb`.
  * Author initial `res://tools/headless_fit_test.gd` (base-rig validation mode) and render front/side/back/portrait contact sheets across morph extremes to compare against `docs/reference_art/01_characters_and_outfits/01..04_*.jpg`.
* **Exit Criteria:**
  * `base_princess.glb` imports cleanly in headless Godot 4.6 (`14,000–16,000 quads`, exact 99 bones, all 19 BlendShapes present, zero NaN normals/tangents).
  * Cranium hairline vertices exhibit `0.0` displacement across all 4 `Face_*` morphs.
  * **Master Skeleton Freeze takes effect** upon Sprint 0.1 sign-off.

#### Sprint 0.2 — Canonical UV Texture Mask Baking & Verification
* **Deliverables:**
  * Author `tools/blender_mcp/bake_canonical_uv_masks.py` operating directly on `base_princess_cage.blend` (`UV0_Face` and `UV0_Body`).
  * Bake `tex_face_sdf.png` (`2048×2048` symmetric yaw-swept Euclidean Signed Distance Field face shadow map).
  * Bake `tex_face_makeup_rgba.png` (`2048×2048` packed `R` blush, `G` eyeshadow/lash, `B` lip tint, `A` Poisson freckles + beauty marks).
  * Bake `tex_body_zones_mask.png` (`2048×2048` quantized nearest-neighbor 7-zone anatomical body culling ID map with 8 px UV dilation).
  * Author `res://tools/headless_uv_mask_audit.gd` to enforce linear import (`srgb = disable`), bilateral SDF symmetry, and zero bilinear edge bleed on body zone IDs.
* **Exit Criteria:**
  * `godot --headless --script res://tools/headless_uv_mask_audit.gd` passes with 0 errors.
  * Headless turntable renders confirm artifact-free cel face shadow transitions across $-180^\circ..+180^\circ$ light yaw and exact per-zone body culling for all 7 zones.

---

## Wave 1: Character, Shader, Wardrobe & Mount Foundation

### Milestone 1: Engine Scaffold, Anime Toon Shader & Character Creator
**Goal:** Ship a playable 60 FPS Character Creator where players customize body, height, face, eyes, makeup, and 3-slot physics-driven modular hair, and persist profiles to JSON.

#### Sprint 1.1 — Godot 4.6 Scaffold, Master Toon Shader & Main Menu
* **Deliverables:**
  * Initialize `project.godot` (Godot 4.6, `Forward+`, built-in Jolt Physics 3D, AgX tonemapping, `addons/vrm/`).
  * Implement `res://scripts/autoloads/graphics_manager.gd` and `res://scripts/autoloads/save_manager.gd`.
  * Author `res://shaders/anime_toon_uber.gdshader` (cel ramp, Face SDF branch, RGBA makeup compositing, 7-zone `hidden_body_zones` bitmask discard, 3-channel palette tinting, vertex-color inverted-hull outline) and `res://shaders/anime_eye_brow_stencil.gdshader` (transparent-queue stencil-read brow/lash overlay).
  * Build Main Menu UI leading into the Character Creator stage scene (`docs/reference_art/05_tracks_and_ui/07_ui_creator_and_race_hud_mockup.jpg`).
* **Exit Criteria:**
  * Both shaders compile cleanly in Forward+ with zero stencil render-queue warnings; Main Menu boots cleanly in headless validation.

#### Sprint 1.2 — Base Princess Integration, 19 Morph Sliders & Instance-Safe Height System
* **Deliverables:**
  * Wire `assets/characters/princess_base/base_princess.glb` and Sprint 0.2 UV masks into `PrincessCharacter.tscn` + `PrincessAppearance.gd`.
  * Implement real-time UI sliders for the 7 Body Volume, 4 Face Structure, and 6 Eye BlendShapes (`docs/reference_art/01_characters_and_outfits/05_face_eye_makeup_palettes.jpg`).
  * Implement continuous Height scaling (`1.48 m – 1.78 m`) combining bone-rest scaling, `Height_Short` / `Height_Tall` BlendShapes, and **per-instance `Skin.duplicate()`** `set_bind_pose()` updates on slider release.
* **Exit Criteria:**
  * Spawning 8 Princess instances at distinct heights (`1.48 m` to `1.78 m`) mutates each instance independently with zero shared-`Skin` corruption and maintains 60 FPS.

#### Sprint 1.3 — Hair Pipeline Tools (Pulled Forward), 3-Slot Modular Hair, Palettes & JSON Persistence
* **Deliverables:**
  * **Pulled Forward from Milestone 2 to resolve dependency ordering:** Author `tools/blender_mcp/clean_and_decimate.py`, `tools/blender_mcp/rig_accessory_chain.py`, and `res://tools/anime_import_postprocess.gd`.
  * Produce, rig, and import the 6 starter hair archetypes (straight, wavy, ringlets, afro puffs, twin-tails, royal braids) split across composable `Hair_Scalp`, `Hair_Bangs` (opaque stencil-write `1`), and `Hair_Back` slots (`docs/reference_art/01_characters_and_outfits/06_modular_hair_system.jpg`) with `SpringBoneSimulator3D` + head/neck `SpringBoneCollisionCapsule3D`.
  * Wire skin tone, dual-gradient iris, hair root-to-tip gradient, RGBA makeup sliders/toggles, and JSON profile save/load (`user://princess_profile.json`).
* **Exit Criteria:**
  * All 6×3 hair combinations attach cleanly to `HairRoot` across all face morphs and heights (`1.48 m – 1.78 m`) without double-translation or forehead clipping; profile saves, reloads, and restores identical appearance headlessly.

---

### Milestone 2: Garment Fitting Pipeline & 3-Weight Royal Wardrobe
* **Sprint 2.1 — Garment Fitting Automation (`fit_garment_to_princess.py`) & Wardrobe DB:**
  * Author `tools/blender_mcp/fit_garment_to_princess.py` (fits garments to `base_princess_cage.blend`, transfers the 7 Body BlendShapes + 44-bone Canonical Cloth Cage weights, auto-computes `hidden_body_zones` bitmask) and `tools/blender_mcp/bake_socket_transforms.py`.
  * Implement `res://scripts/autoloads/wardrobe_db.gd` and expand `res://tools/headless_fit_test.gd` for full garment-culling & morph-sweep regression checks.
* **Sprint 2.2 — Light, Medium & Heavy Outfits + Headpieces:**
  * Produce and validate starter Light (Silk Riding Habit), Medium ( Armored Courser Dress), and Heavy (Jousting Plate Ballgown) outfits + 4 tiaras/helms (`07_armor_and_dress_tiers.jpg`), wired to `SpringBoneSimulator3D` split-skirt chains and 3-channel shader palettes.

### Milestone 3: Canonical Mount Rig, Rider `IKModifier3D` Stack & Tack
* **Sprint 3.1:** Import/bootstrap `assets/mounts/mount_base/mount_base.glb` (quadruped rig + gaits) and implement the 4 core mount variants (Palfrey, Courser, Destrier, Unicorn; `02_mounts_and_weapons/01_core_mounts.jpg`).
* **Sprint 3.2:** Mount the customized Princess onto `PelvisSaddleAnchor` with Godot 4.6 `IKModifier3D` stack (`TwoBoneIK3D` stirrups & reins, `BoneTwistDisperser3D`, `LookAtModifier3D`), height `motion_scale` compensation, split-skirt horse-straddle collision capsules, and aerodynamic velocity injection into hair/cape springs.

---

## Wave 2: Track 1 Racing, Dual-HP Combat, Rivals & Prince Snatch Slice

### Milestone 4: Track 1 (*Fantasy English Countryside*) Greybox & Arcade Mount Handling
* **Sprint 4.1:** Jolt raycast/suspension mount controller, 4-button arcade controls + optional steering/aim assists, drift-boost charges, jump pads, and camera juice.
* **Sprint 4.2:** Greybox spline & 3-act layout for **Track 1: *Fantasy English Countryside — "Meadowbrook Royal Chase"*** (`05_tracks_and_ui/01..03_*`), lap/progress tracking (`race_director.gd`), and Race HUD (`06_race_hud.jpg`).

### Milestone 5: Dual-HP Combat (*Tumble* / *Winded*), 5 Weapons & Stuffed Dummy Range
* **Sprint 5.1:** Implement the 5 royal weapons (Jousting Lance, Steel War-Fan, Ribbon Whip, Royal Recurve Bow, Scepter Mace) with socket swaps and hitbox/hurtbox state machines.
* **Sprint 5.2:** Implement Dual-HP gauges (*Tumble* posture break vs. *Winded* stamina drain) and populate Track 1 with M5 stuffed-doll training dummies and stuffed target Prince (`04_mobs_and_obstacles/01..02_*`).

### Milestone 6: 7 Rival Princess AI Racers & Track 1 Art Pass
* **Sprint 6.1:** Implement the complete **7 Rival Princesses** (presets built on `base_princess.glb` + signature outfits/mounts/AI combat personalities defined in `storyboard.md`).
* **Sprint 6.2:** Full anime environment art pass on Track 1 (*Fantasy English Countryside*) while maintaining `< 16.6 ms` frame times with 8 active mounted racers.

### Milestone 7: Real Track Mobs, Hazards & The Prince Snatch Climax
* **Sprint 7.1:** Replace Track 1 stuffed dummies with animated real mobs and hazards (`04_mobs_and_obstacles/03_*`).
* **Sprint 7.2:** Implement Act 3 Carriage / Tower **Prince Snatch Climax** (Track 1 target: **Prince Cedric of Meadowbrook**), side-saddle passenger carry physics, sprint-to-altar finish, and Podium cutscenes.

---

## Wave 3 & Wave 4: Royal Hub, Progression, Multi-Track Cup & Release
* **Milestone 8 (Sprints 8.1–8.2):** 3D Royal Hub courtyard, Dressmaker Boutique, Royal Stables, Armory, and Trophy Pavilion.
* **Milestone 9 (Sprints 9.1–9.2):** Currencies, Prince Boon passive perks, unlockable **Alicorn** mythic mount tier (`02_mounts_and_weapons/02..03_*`), SFX/VO & hit-stop juice.
* **Milestone 10 (Sprints 10.1–10.2):** Author Tracks 2–4 (*Ironcrest Mountain Forge*, *Nimbus Skyway*, *Warlock's Descent*) and their 3 Princes + signature Boons.
* **Milestone 11 (Sprints 11.1–11.2):** Godot 4.6 Shader Baker pre-compilation, LOD/spring-bone scaling verification, 8-racer 60 FPS soak test, and desktop release builds.