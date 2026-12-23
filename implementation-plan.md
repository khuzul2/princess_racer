# Implementation Plan — Princess Combat Racer

## Roadmap Overview
* **Wave 0 (Autonomous Canonical Asset Bootstrap):** Milestone 0 (Sprints 0.1–0.2) — Unblocks all downstream character, shader, hair, and wardrobe sprints with zero human-in-the-loop modeling gaps.
* **Wave 1 (Character, Wardrobe, Royal Couturier & Mounts Configurator Foundation):** Milestones 1–3 (Sprints 1.1–3.7) — Godot 4.6+ scaffold, Anime Toon Uber-Shader, Princess Character Creator, Modular Hair & Wardrobe, **Royal Couturier In-Game Clothes Creator & 107-Item Texture/UV Quality Auditor (Locked Option B)**, **10-Mount Canonical Rigs (5 Terrestrial & 5 Flying, Base & Elite), Mounts Configurator & Mounted Rider IK**.
* **Wave 2 (Track 1 Racing & Mounted Combat Slice):** Milestones 4–7 (Sprints 4.1–7.2) — Track 1 (*Fantasy English Countryside* greybox → art pass), Dual-HP Combat, Stuffed Dummies → Real Mobs, 7 Rival AI Racers, and Prince Snatch Climax.
* **Wave 3 (3D Royal Hub, High Eyrie Progression, Aerial Flight Engine & Economy):** Milestones 8–9 (Sprints 8.1–9.3) — 3D Royal Hub & High Eyrie Sky-Dock integration, Boutique/Stables progression locks, Royal Wing License, **120 Hz Aerial Flight Engine** for the Sky-Wing Division (**Pegasus**, **Griffin**, **Wyvern** base trio + **Alicorn** & **Sovereign Dragon** elites), Audio & Juice.
* **Wave 4 (Ground & Sky Championship Cups + Release):** Milestones 10–11 (Sprints 10.1–11.2) — Ground Cup Tracks G2–G3 (*Ironcrest*, *Warlock's Descent*), Flight-Gated **Sky-Wing Regatta Cup** Tracks S1–S3 (*Reedcrown Valley*, *Nimbus Skyway*, *Stormspire Eyrie* + *High-Sky Kingdom Regattas*), Shader Baker pre-compilation, dual Ground & Sky 8-racer 60 FPS soak & release packaging.

---

## Wave 0: Autonomous Canonical Asset Bootstrap

### Milestone 0: Canonical Base Princess Rig & UV Mask Pipeline
**Goal:** Deterministically construct `base_princess.glb` (`~14k–16k quads`, `99-bone Frozen Master Skeleton`, `42 BlendShapes` — `12 Body + 4 Jaw + 24 Facial Feature + 2 Height`) and bake its 12 pixel-aligned canonical linear UV masks & atlases before Milestone 1 begins.

#### Sprint 0.1 — Deterministic Base Princess Bootstrap (`base_princess.glb`)
* **Deliverables:**
  * Stage open-licensed CC0 / VRM 1.0 neutral A-pose anime humanoid seed at `assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm`.
  * Author `tools/blender_mcp/bootstrap_canonical_princess.py` to normalize the 55 VRM 1.0 humanoid bones, inject the 44 Canonical Cloth Cage bones (8 radial split-skirt chains + 3 cape chains = **99 bones**), author socket markers (`HairRoot`, `HeadpieceSocket`, `WeaponGrip_R/L`, `BackHolster`, `PelvisSaddleAnchor`), generate all **19 BlendShapes** (`7 Body + 4 Face + 6 Eye + 2 Height`) with the **Cranium Seam Lock**, bake tangent-smoothed outline vertex colors, and export `base_princess_cage.blend` + `base_princess.glb`.
  * Author initial `res://tools/headless_fit_test.gd` (base-rig validation mode) and render front/side/back/portrait contact sheets across morph extremes to compare against `docs/reference_art/01_characters_and_outfits/01..04_*.jpg`.
* **Exit Criteria:**
  * `base_princess.glb` imports cleanly in headless Godot 4.7 (`14,000–16,000 quads`, exact 99 bones, all 42 BlendShapes present, zero NaN normals/tangents).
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
  * Build Main Menu UI leading into the Character Creator stage scene in full compliance with `docs/UI_STYLE_GUIDE.md` (*Royal Tournament Heraldry* chrome, live 3D Princess stage, `Cinzel-Bold` / `Nunito-SemiBold` typography) and `docs/reference_art/05_tracks_and_ui/07_ui_creator_and_race_hud_mockup.jpg`.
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
  * Author `tools/blender_mcp/fit_garment_to_princess.py` (builds/fits 57 concentric-shell skinned garments & shoes to `base_princess_cage.blend`, transfers all 12 Body BlendShapes + corrective `Tuck_*` morphs + 44-bone Canonical Cloth Cage weights, computes `hidden_body_zones` bitmask & `active_cloth_chains`) and `tools/blender_mcp/bake_socket_transforms.py` (bakes `socket_transforms.json` + builds/rigs 50 socket hats & accessories).
  * Implement `res://scripts/autoloads/wardrobe_db.gd` and expand `res://tools/headless_fit_test.gd` for full garment-culling & morph-sweep regression checks.
* **Sprint 2.2 — Light, Medium & Heavy Outfits + Headpieces:**
  * Produce and validate starter Light (Silk Riding Habit), Medium ( Armored Courser Dress), and Heavy (Jousting Plate Ballgown) outfits + 4 tiaras/helms (`07_armor_and_dress_tiers.jpg`), wired to `SpringBoneSimulator3D` split-skirt chains and 3-channel shader palettes.
* **[x] Sprint 2.3 — Royal Couturier Phase 1 (Locked Option B — Completed & Verified `EXIT 0`): 107-Item Texture/UV Quality Auditor, Master Archetypes, Parametric Cuts & Custom Texture Upload:**
  * **Deliverables:**
    * Build `res://scenes/ui/clothes_creator.tscn` + `res://scripts/ui/clothes_creator.gd` in **`Style 1 — Refined Royal Glass`** (`RoyalAtelierThemeBuilder.GLASS_*`, 1:1 shared `RoyalStageBackdrop` & `Studio ▾` drawer parity), accessible directly from `Royal Persona → Wardrobe` (`[ Design / Audit Piece ]` across both `UV0_Body` Base Lingerie and all 13 garment/accessory slots).
    * Implement **`Inspect & Audit` Mode** across all 107 built-in garments, 16 base-layer lingerie styles, and custom pieces: real-time `ArrayMesh` `UV0`/`UV2` wireframe dock (`2048×2048`), 8 one-click diagnostic shader overlays (*Texel Density `px/cm` & UV Checkerboard*, *`UV2` 3-Channel Dye Zones*, *Filigree/Lace Scissor `R/B`*, *Damask/Crevice AO `G`*, *Tangent Normals*, *7-Zone Body Occlusion X-Ray*, *`COLOR_0` Welded Outline Normals*, *`CUSTOM0` Planar-DAT Cloth Weights*), automated Pass/Warn quality scorecard, `[ Export 2048px UV Guide PNG ]`, and `[ Clone as Custom Piece ]`.
    * Curate Master Parametric Archetype shells (plus `UV0_Body` skin-conformal Lingerie/Bodysuit/Hosiery substrate) with `2–3` silhouette Shape Keys (`Shape_Flare`, `Shape_Puff`, `Shape_Collar` via `fit_garment_to_princess.py`) and add `0.00 ms` parametric cut uniforms (`cut_hem_v_max`, `cut_slit_depth_lr`, `cut_asymmetry`, `cut_scallop_amp_freq`, `cut_neckline_depth`, `cut_edge_trim_width`) to `anime_toon_uber.gdshader`, `anime_cloth_translucent.gdshader`, and `anime_toon_outline.gdshader`—coupled to `ContinuumClothLattice` lower-row aerodynamic area scaling and automatic `hidden_body_zones` unculling when cuts expose skin.
    * Support **Custom PNG/JPG/WebP Texture Upload** (`UV Scale`, `Rotation`, `Offset`, *Full-Color Albedo* vs. *3-Channel Dyeable Mask*), `user://custom_garments/<design_id>/` JSON/PNG serialization, auto-rendered `4× MSAA` `card.png` portrait generation, and live `WardrobeDB` custom-piece registration.
  * **Exit Criteria:**
    * All 107 built-in garments and 16 lingerie bases open cleanly in `Inspect & Audit` mode with verified texel-density/UV metrics and `2048×2048` UV guide PNG export; custom parametric/uploaded-texture pieces save, reload, auto-generate `4× MSAA` Wardrobe cards, deform clip-free across all 14 Body+Height morphs, and add `~0.00 ms` overhead in headless & Vulkan verification.
* **[x] Sprint 2.4 — Royal Couturier Phase 2 (Locked Option B — Completed & Verified `EXIT 0`): Layered 2D/3D Paint, Symmetrical Decal Stamps & Alpha-Scissors Cutout Atelier:**
  * **Deliverables:**
    * Implement dual synchronized **3D Raycast Barycentric-UV Painting** (directly on the live 3D Princess/Mannequin across `UV0_Body` lingerie and 3D garment shells) + docked **`2D Pattern Paint Canvas`** with 1-click **X-Mirror Symmetry** and a 20-step stroke/layer undo stack.
    * Implement `CoutureLayerBaker` (`res://scripts/character/couture_layer_baker.gd`), an offscreen `2048×2048` `SubViewport` GPU compositor (`< 0.5 ms`/stroke) managing a non-destructive layer stack: *Base Fabric/Uploaded Pattern*, *Brush/Fill/Ombré Gradient Layers* (targeting Full-Color Albedo or `Primary / Secondary / Trim / Metallic / Sheer Lace` channels), *Heraldic & Couture Stamp/Sticker Layers* (crests, lace borders, corset lacing, bows + user PNG stickers), and *Alpha-Scissors Cutout Layer*.
    * Add a GPU 2D distance-field **Auto-Border Seam/Lace Binding Pass** around player-carved Alpha-Scissors cutouts (wrapping `2–8 px` gold piping, seam stitching, or scalloped lace along custom necklines, keyholes, straps, and hems) + automatic per-design body skin-occlusion sync so exposed skin renders cleanly with zero body cavities.
    * Implement **Flatten-on-Save Race Packaging** (`albedo_cutout_rgba.png` + `zone_mask_rgba.png` + `garment.json` + `card.png` in `user://custom_garments/<design_id>/`) and author `res://tools/headless_couturier_verify.gd`.
  * **Exit Criteria:**
    * `godot --headless --fixed-fps 60 --script res://tools/headless_couturier_verify.gd` passes (`EXIT 0`); custom painted & Alpha-Scissors-cut lingerie, skirts, tops, and coats maintain `< 16.6 ms` (60 FPS) in an 8-racer Vulkan Forward+ test with Planar-DAT GPU cloth physics and mounted saddle clearance intact.

### Milestone 3: Canonical 10-Mount Roster, Smooth Animation Rigs, Mounts Configurator & Rider IK
**Goal:** Deliver a playable 60 FPS **Mounts Configurator** (*Royal Stables & High Eyrie*) featuring **10 fixed, high-craft, ultra-smoothly animated mounts** across Terrestrial and Flying divisions (**3 Base Terrestrial**: `Pony`, `Horse`, `Unicorn` + **2 Elite Terrestrial**: `Celestial Kirin`, `Sun-Mane Royal Lion`; **3 Base Flying**: `Griffin`, `Wyvern`, `Pegasus` + **2 Elite Flying**: `Alicorn`, `Sovereign Dragon`), dynamic multi-region color/pattern customization (eyes, coat/fur/plumage/scales, manes/tails, wings, horns/claws/hooves, and tack), JSON persistence, and Mounted Princess `IKModifier3D` saddle integration.

#### Sprint 3.1 — Mount Data Schema, Multi-Zone Shader Extensions & Terrestrial Mounts (`5 Mounts`)
* **Deliverables:**
  * Author `MountData` (`.tres` definitions in `res://data/mounts/` partitioned by `MountDomain.GROUND` vs. `MountDomain.SKY` and `MountTier.CORE` [Base] vs. `MountTier.MASTER_SOVEREIGN` [Elite]), `MountsProfile` per-mount color/pattern persistence in `res://scripts/autoloads/save_manager.gd` (`user://mounts_profile.json` + equipped Ground & Flying mount IDs), and mount registration in `res://scripts/autoloads/wardrobe_db.gd`.
  * Extend `res://shaders/anime_toon_uber.gdshader` with species coat/scale pattern mask blending, draconic scale/feather specular sheen, and backlit wing membrane/pinion translucency; wire separated mount eye geometry to `res://shaders/anime_eye_iris.gdshader`.
  * Author `tools/blender_mcp/bootstrap_canonical_mounts.py` (Terrestrial Quadruped pipeline) to construct `assets/mounts/mount_base/mount_base.glb` (with floating `Scapula_L/R`, separated blinking eyelids & jewel eyes, `SpringBoneSimulator3D` mane/tail chains, standardized tack sockets, and baked 60 FPS quaternion gait loops) and export the **5 Terrestrial Mounts**: **3 Base** (`Pony`, `Horse`, `Unicorn`) + **2 Elite** (`Celestial Kirin`, `Sun-Mane Royal Lion`; `<= 9,000 tris` each) with linear region/pattern UV masks.
* **Exit Criteria:**
  * All 5 Terrestrial `.glb` mounts and `.tres` definitions import cleanly in headless Godot 4.7 (`<= 9,000 tris`, zero NaN transforms, clean 60 FPS `anim_idle`, `anim_move_slow`, `anim_move_fast`, and `anim_signature` animation loops).

#### Sprint 3.2 — Sky-Wing Flying Mounts (`5 Mounts`: `Griffin`, `Wyvern`, `Pegasus`, `Alicorn`, `Sovereign Dragon`) & `MountAliveModifier3D`
* **Deliverables:**
  * Extend `tools/blender_mcp/bootstrap_canonical_mounts.py` (Winged Quadruped & 2-Legged Wyvern pipelines) to build `assets/mounts/mount_base/mount_winged_base.glb` (with bilateral 14-bone articulated folding wings + undulating `Tail_01..06`) and export the **5 Flying Mounts**: **3 Base Flying** (`Griffin`, `Wyvern`, `Pegasus`) + **2 Elite Flying** (`Alicorn`, `Sovereign Dragon`; `<= 11,000 tris` LOD0 / `<= 4,500 tris` LOD1 at `30 m`) with baked 60 FPS `anim_idle`, `anim_move_slow` (Hover), `anim_move_fast` (Soar), and `anim_signature` (Dive-Fold) loops.
  * Implement `MountCharacter` (`res://scenes/entities/mount_character.tscn` + `res://scripts/racing/mount_character.gd`) with `AnimationPlayer` smooth cross-fades, `MountAliveModifier3D` (continuous breathing, blinking, ear flicks, camera look-at, wingtip micro-flutter), `SpringBoneSimulator3D` wind gusts, and `res://tools/headless_mount_audit.gd`.
  * Render multi-angle Forward+ turnaround and wing-fold contact sheets across all 10 mounts for **Human Taste Gate** visual parity review.
* **Exit Criteria:**
  * `godot --headless --script res://tools/headless_mount_audit.gd` passes across all 10 mounts (5 Terrestrial + 5 Flying) with 0 errors, verified poly/bone budgets, and smooth wing-fold kinematics.

#### Sprint 3.3 — 3-Tab Mounts Configurator UI (`mounts_configurator.tscn`) & Rider `IKModifier3D` Saddle Stack
* **Deliverables:**
  * Build the playable 60 FPS **3-Tab Royal Stables Mounts Configurator** (`res://scenes/ui/mounts_configurator.tscn` + `res://scripts/ui/mounts_configurator.gd`) wired from `main_menu.tscn`, styled per `docs/UI_STYLE_GUIDE.md` §5.2–5.3 (*Royal Tournament Heraldry* unified configurator shell, `Cinzel-Bold` / `Nunito-SemiBold`, `66.5%` open Forward+ AgX 3D turntable stage):
    * **Tab 1 (`Mounts`):** `[ ✦ Terrestrial (5) | ✦ Flying (5) ]` switcher + `4× MSAA` 3D portrait cards (`res://scenes/ui/art/cards/mount_*.png`) grouped into `Base` (3) and `Elite Sovereign` (2), compact stat bars, and `[ Show Royal Saddle & Tack ]` / `[ Preview Princess Rider ]` toggles.
    * **Tab 2 (`Coat & Wings`) & Tab 3 (`Mane, Eyes & Tack`):** Species-labeled jewel swatches + custom color pickers for Coat/Fur/Plumage/Scales, Pattern Masks (`Solid`, `Blaze & Socks`, `Dappled / Rosettes`, `Draconic / Stripes`), Wing Coverts/Membranes/Tips, Root-to-Tip Mane/Tail gradients, Anime Jewel Eyes + 6 Iris Styles, Horns/Claws/Beak/Hooves, and toggleable Royal Saddle/Tack.
    * **Live Stage Controls:** Domain-adaptive animation gait/flight switcher (`Idle`, `Trot / Hover`, `Gallop / Soar`, `Rear / Dive`), Atmosphere presets, `[ Wind Gust ]`, and `Randomize / Reset / Equip & Save` (`user://mounts_profile.json`).
  * Implement Mounted Princess `SaddleAnchor` attachment with Godot 4.7 `TwoBoneIK3D` (`Stirrup_L/R` & `ReinBit_L/R`), per-instance `Skin.duplicate()` height compensation (`1.48 m – 1.78 m`), and seated straddle pose.
* **Exit Criteria:**
  * All 10 mounts customize, animate at locked 60 FPS (`< 16.6 ms` 8-mount budget verified), seat custom Princess riders across `1.48 m – 1.78 m` heights without shared-`Skin` corruption, and round-trip cleanly to `user://mounts_profile.json` in headless & Vulkan Forward+ verification.

#### Sprint 3.4 — V6 Hard-Gated Pipeline Tooling, Multi-Angle `60 FPS` `.mp4` Video Harness & Dynamic Saddle Zero-Clipping
* **Deliverables:**
  * Upgrade `res://tools/render_mount_cards_and_sheets.gd` (`--mode=video-models` & `--mode=video-anims` + `ffmpeg` `H.264 yuv420p` `60 FPS` encoder) to render multi-angle `4× MSAA` Vulkan Forward+ `.mp4` 360° model turntables (bare `Mount_Body` + assembled) and 4-angle animation `.mp4` videos (`True Side Profile`, `Front 3/4`, `Rear 3/4`, `Close-Up Saddle/Wings`, bare & with clothed rider) for independent `asset-step-auditor` and Human Gate B/C reviews.
  * Upgrade `res://tools/headless_mount_audit.gd` with hard V6 gates: `G18` (`X = 0` bilateral bare-body symmetry & zero open/concave neck-shoulder cavities), `G19` (clean non-Voronoi UV island count/area smoothness — `0` patchwork shard UVs), `G20` (60-frame dynamic BVH `Mount_Body`-vs-`Mount_Tack` girth/pad/skirt zero-penetration check across all 4 clips), `G21` (kinematic forward-propulsion foot-velocity assertion: `mean(d(foot_forward)/dt) < 0` in ground stance & `> 0` in aerial swing — **zero backwards gaits**), and `G22` (avian 2-D `(u_span, v_chord)` feather-bone flex + flexed-wrist recovery upstroke & pronation/supination invariants).
  * Fix dynamic saddle/girth clipping across `mount_horse`, `mount_unicorn`, `mount_kirin`, `mount_pony`, and `mount_pegasus` via torso-vs-limb weight isolation + barycentric `Mount_Body` → `Mount_Tack` girth/pad/skirt weight transfer (`+12 mm` normal clearance).

#### Sprint 3.5 — Gate A Reference Package (`NO MODELING BEFORE HUMAN GATE A APPROVAL`)
* **Deliverables:**
  * Gather real-world species anatomical & locomotion video breakdowns (feline walk/2-beat trot/circular rotary gallop; equine 4-beat gallop; eagle/swan power-downstroke primary-feather upward flex & flexed-wrist recovery upstroke feather slotting; draconic hexapod/wyvern patagium anatomy).
  * Generate clean Nano Banana 3 orthographic multiview studio turnaround sheets (`Front`, `Left Side`, `Back`, `3/4` — bare `Mount_Body` strictly separated from modular `Mount_Mane`/`Mount_Tack`) for the **4 Full Ground-Up Model Rebuilds** (`Sun-Mane Royal Lion`, `Suncrest Griffin`, `Sovereign Dragon`, `Tempest Wyvern`) plus **Nano Banana locomotion/wingbeat keyframe reference sheets** for feline gaits, avian feathered wingbeats, and draconic bat-wing flight.
  * Pass independent `asset-step-auditor` Gate A critique and **PAUSE for Human Gate A Reference Review**.

#### Sprint 3.6 — Gate B Symmetrical 3D Model Rebuilds & Multi-Angle `.mp4` Turntable Sign-Off (`NO ANIMATIONS BEFORE HUMAN GATE B APPROVAL`)
* **Deliverables (Executed Strictly AFTER Human Gate A Approval):**
  * **`Sun-Mane Royal Lion` (`mount_lion`):** Multiview Tripo HD + Quad Remesh → strict Blender `X = 0` bilateral symmetrization, watertight bare neck/shoulder musculature (`0` cavities), clean seam-unwrapped non-Voronoi UVs (`0` geometric patchwork texture shards), ~5,400-tri smooth body + separate modular `Mount_Mane` + barycentric `Mount_Tack`.
  * **`Suncrest Griffin` (`mount_griffin` — Complete Ground-Up Redo):** Retire severed Wolf+Eagle Franken-mesh; build cohesive unified eagle-lion chimera body (`~5,000` tris, `X = 0` symmetrical, clean UVs) + separate modular neck/chest ruff + 2-D `(u_span, v_chord)` feathered 4-tier wings + barycentric `Mount_Tack`.
  * **`Sovereign Dragon` (`mount_dragon`) & `Tempest Wyvern` (`mount_wyvern` — Full Rebuilds):** Retire `2,550`-tri amputated Dragon and misplaced-eye Velociraptor Wyvern; build cohesive X-symmetrical bodies (`~5,000–5,400` tris) with true upper-temporal orbital jewel eyes, dorsal scapular wing-root sockets (`-15 mm` welded), and continuous vertex-stitched 5-panel patagium membranes (`propatagium` + `plagiopatagium` welded to actual ribcage + `3` inter-digit webs, `0` gaps).
  * **`Astral Alicorn` & `Celestial Pegasus` Wing Rig Upgrade:** Upgrade `Avian4TierWings` to 2-D `(u_span, v_chord)` parametric skinning across `WingPrimary1..3_L/R`, `WingSecondary1..2_L/R`, and `WingCovert1..2_L/R`.
  * Render `60 FPS` `4× MSAA` `.mp4` 360° bare & assembled turntable + close-up videos for every model, pass independent `asset-step-auditor` Gate B `.mp4` audit, and **PAUSE for Human Gate B Model Video Review**.

#### Sprint 3.7 — Gate C Biomechanical Animations, Forward-Gait Proof & Multi-Angle `.mp4` Animation Sign-Off
* **Deliverables (Executed Strictly AFTER Human Gate B Approval):**
  * Author forward-propelling feline gaits on `mount_lion` (correct stance-backward / swing-forward phase kinematics verified by `G21`), realistic supple-feathered avian wingbeats on `Alicorn`, `Pegasus`, and `Griffin` (asymmetric wingtip scoop arc, full-span power downstroke with upward primary-feather bend, flexed-wrist inward recovery upstroke with supination & Venetian-blind feather slotting, plus slow flap-and-glide `Soar` verified by `G22`), and cohesive draconic flight/ground cycles on `Dragon` and `Wyvern`.
  * Render `60 FPS` `4× MSAA` 4-angle `.mp4` animation videos (`Side Profile`, `Front 3/4`, `Rear 3/4`, `Close-Up Saddle/Wings`, bare & with clothed rider) for every clip across all affected mounts, pass `headless_mount_audit.gd` (`G13–G22`), pass independent `asset-step-auditor` Gate C `.mp4` video audit, and **PAUSE for Human Gate C Animation Video Review** before final `.exe` bundle & Milestone 3 re-audit.

> **Tracked Open Cross-Thread Task [HOLD — Princess Hair Shading & Wind/Movement Physics R&D]:**
> Mount fur, manes, chest ruffs, and tail plumes — particularly `mount_lion`'s `Mount_Mane` — remain modular separate meshes ready for a unified fur/hair upgrade. Once the parallel Princess Hair R&D conversation finalizes realistic anime hair rendering and wind/movement physics, port and apply that solution across all mount manes/collars/tails.

---

## Wave 2: Track G1 Ground Racing, Dual-HP Combat, Rivals & Prince Snatch Slice

### Milestone 4: Track G1 (*Fantasy English Countryside*) Greybox & Polymorphic Mount Handling
* **Sprint 4.1:** Polymorphic `RacerEntity` `LocomotionController` interface (`GroundLocomotionController` Jolt raycast/suspension active for Ground Races; clean seam reserved for Milestone 9 `AerialLocomotionController`), 4-button arcade controls + optional steering/aim assists, drift-boost charges, jump pads, and camera juice.
* **Sprint 4.2:** Greybox spline & 3-act layout for **Track G1: *Fantasy English Countryside — "Meadowbrook Royal Chase"*** (`05_tracks_and_ui/01..03_*`), 3D `Curve3D` arc-length progress tracking + strict `RaceDomain` (`GROUND` vs. `SKY`) entry gating in `race_director.gd`, and Race HUD (`04_in_race_hud_mockup.jpg`, `docs/UI_STYLE_GUIDE.md` §5.5).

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

## Wave 3 & Wave 4: Royal Hub, Sky-Wing Flying Mounts, Two-Division Cups & Release

### Milestone 8: 3D Royal Hub, Royal Stables & High Eyrie Sky-Dock Integration
* **Sprint 8.1:** 3D Royal Hub courtyard, Dressmaker Boutique, Armory, Trophy Pavilion, and two-division Championship Cup Board displaying **Ground Races** and locked **Sky Races** (*"Requires an Unlocked Flying Mount"*) styled per `docs/UI_STYLE_GUIDE.md` §5.3–5.4.
* **Sprint 8.2:** Embed the Milestone 3 **Mounts Configurator** directly into the 3D Hub's **Royal Stables** (Terrestrial Mounts) and **High Eyrie Sky-Dock** (elevated launch terrace above the Stables wired to `SaveManager.has_unlocked_flying_mount()`, dual equipped `Ground Mount` / `Sky Mount` slots, progression unlock badges, and the Royal Wing License starter choice stage).

### Milestone 9: Economy, Royal Wing License & 120 Hz Aerial Flight Engine
* **Sprint 9.1 — Economy, Royal Wing License & Elite Mount Progression Gates:**
  * Implement Royal Ribbons & Star Oats economy, Prince Boon passive perks, dual-path **Royal Wing License** unlock trigger (Track G2 win OR Star Oats milestone), starter flyer claim UI (**Pegasus, Griffin, or Wyvern**), and campaign progression unlock gates for the Elite Terrestrial mount and Elite Flying mounts (**Alicorn** & **Sovereign Dragon**).
* **Sprint 9.2 — 120 Hz Flight Engine, `WingClearanceModifier3D` & Wingspan Camera (**Human Taste Gate 2**):**
  * Bind the Milestone 3 Flying Mounts (**Pegasus**, **Griffin**, **Wyvern**, **Alicorn**, and **Sovereign Dragon**) to `AerialLocomotionController` (cliff-ledge `Perched → Leap` launch, pitch-for-speed dive/climb energy exchange, Air-Brake Tail-Flare **Sky-Drifts**, Low-Altitude Skim Rush, 8-ray curved trajectory floor look-ahead, gate-lintel ducking, and `WindRoadAssist` 3D spline corridor trim), `WingClearanceModifier3D` (asymmetric inside-wing wall tuck), wingspan-bounding `FlightCamera3D`, `WingtipWakeRibbon3D`, and `res://tools/headless_flight_test.gd`.
  * Pause for **Human Taste Gate 2** in-flight contact-sheet review across active Sky-Drift banking, canyon inside-wing tuck, and dive-fold poses.
* **Sprint 9.3 — Aerial Combat, Mid-Air Anti-DNF Recovery & Sky Audio Juice:**
  * Implement Flying Mount primary & signature attacks (Gale Buffet / Valkyrie Sky-Dive, Talon Swoop / Screech & Pounce, Barbed Tail-Lash / Stormscale Blitz, Cinder Breath / Sovereign Ember Jet), 3D ellipsoidal Auto-Flank weapon targeting, mid-air *Aerial Swoop-Catch* & *Gliding Catch-Breath* recovery, turn-panned ground-skim wind rush, musical Wind-Bell harmonics, and hit-stop juice.

### Milestone 10: Ground Royal Cup & Flight-Gated Sky-Wing Regatta Cup Expansion
* **Sprint 10.1 — Ground Royal Cup Tracks G2 & G3:**
  * Author **Track G2 (*Ironcrest Citadel — "Forgefire Viaduct"*)** + **Prince Alaric** (triggers Royal Wing License) and **Track G3 (*Warlock's Descent — "Thornspire Gauntlet"*)** + **Prince Dorian** (completes Ground Cup toward the Elite Terrestrial Mount).
* **Sprint 10.2 — Sky-Wing Regatta Cup Tracks S1 & S2 (Flight-Gated):**
  * Author **Track S1 (*Reedcrown Valley — "Maple Mist & Sea of Clouds"*)** (*Above the Forgotten Kingdom*-inspired 8-flyer cliff-ledge leap, opaque dithered maple canopy cutaway, river waterfall arches, ascending musical Wind-Bell rings through the cloud deck, and Imperial Sky-Barge Snatch of **Prince Kaelen**) and **Track S2 (*Nimbus Skyway — "Celestial Regatta"*)** (cloud-whale thermals and Royal Sky-Galleon Snatch of **Prince Lucian**).
* **Sprint 10.3 — Sky Cup Finale Track S3, High-Sky Kingdom Regattas & 7-Rival Sky AI:**
  * Author **Track S3 (*Stormspire Eyrie — "Sovereign's Roost"*)** + **Prince Cassian** (unlocking the **Higher-Tier Sovereign Dragon**), author **Meadowbrook High-Sky Regatta** & **Ironcrest Cloud-Forge Regatta** aerial ring courses, and wire 7-Rival Sky Mount AI flight/combat personalities.

### Milestone 11: Shader Baker, Dual Ground/Sky 8-Racer 60 FPS Soak & Release
* **Sprint 11.1:** Godot 4.6+ Shader Baker pre-compilation (including wing translucency & opaque sightline dither variants) and distance-based spring-bone (`35 m`) + winged-mount/wake (`30 m`) LOD scaling verification.
* **Sprint 11.2:** Execute automated **8-Racer Ground Soak Test** AND **8-Flyer Sky Soak Test** (`< 16.6 ms` locked 60 FPS in Vulkan Forward+ under full wingspan, dual vortex wakes, and cloud-deck load) and package desktop release builds.