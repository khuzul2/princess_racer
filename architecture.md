# Technical Architecture — Princess Combat Racer

## 1. Engine Stack & Frame Budget
* **Engine:** Godot 4.6+ (`4.7-stable` active local CLI, `Forward+` Clustered Renderer).
* **Physics:** Built-in **Jolt Physics 3D** (deterministic constraint solver, high-speed CCD for mounted lances/projectiles, zero ragdoll explosion).
* **Color Pipeline:** Linear rendering with **AgX** tonemapping + cel-shaded anime post-grade; MSAA 4x + FXAA fallback managed by `res://scripts/autoloads/graphics_manager.gd`.
* **VRM Ecosystem:** `godot-vrm` (`addons/vrm/` + companion `addons/Godot-MToon-Shader/` importer dependency; all runtime materials re-bound to `res://shaders/anime_toon_uber.gdshader`) for VRM 1.0 humanoid bone mapping, spring-bone metadata interop, and expression bindings.
* **Target Performance:** Locked **60 FPS (`16.6 ms` frame budget)** on mid-range desktop GPUs with **8 simultaneous mounted Princess racers**, active track mobs, and combat VFX.
  * Per-Racer Geometry Budget (Princess + Garment + Hair + Mount + Weapon): `<= 38,000 triangles` at LOD0 (`base_princess.glb` target: `14,000–16,000 quads` / `~28k–32k tris` before body-zone culling; visible body + outfit `<= 22k tris`; Ground Mount `<= 9,000 tris`; Sky-Wing Flying Mount `<= 11,000 tris` at LOD0 with automatic `<= 4,500 tris` LOD1 swap beyond `30 m`).
  * Per-Racer Active Physics Bones: `<= 28` simulated spring joints (`SpringBoneSimulator3D`) at LOD0; disabled beyond `35 m` by `GraphicsManager` (Flying Mount wing articulation runs analytically via `AnimationTree` + `WingClearanceModifier3D` with zero extra spring-bone budget overhead).

---

## 2. Canonical Base Princess Rig & Bootstrap Architecture (`Milestone 0`)

### 2.1 Why a Deterministic Seed-to-Canonical Pipeline Is Used
Text-to-3D generators cannot synthesize animation-ready anime facial topology (isolated eye sockets, iris/highlight planes, inner mouth cavity, brow quads) or non-intersecting morph targets. Instead, **Sprint 0.1** executes `tools/blender_mcp/bootstrap_canonical_princess.py` on a clean CC0 / VRM 1.0 neutral A-pose anime humanoid seed (`seed_vroid_v1.vrm` at `1.63 m` nominal height, `~14k–16k quads`, clean symmetric UVs across `UV0_Face` and `UV0_Body`) to deterministically construct `base_princess_cage.blend` and export `assets/characters/princess_base/base_princess.glb`.

### 2.2 The 99-Bone Frozen Master Skeleton
`bootstrap_canonical_princess.py` normalizes the humanoid rig and injects the pre-reserved **Canonical Cloth Cage** so all future skirts, capes, and dresses bind via deterministic weight transfer without adding per-garment skeletons:
* **55 VRM 1.0 Humanoid Core Bones:** Standard hips-to-head spine (`Hips`, `Spine`, `Chest`, `UpperChest`, `Neck`, `Head`),雙 shoulders/arms/15-bone hands, legs/feet/toes, plus `Eye_L`, `Eye_R`, and `Jaw`.
* **44 Pre-Reserved Canonical Cloth Cage Bones:**
  * **8 Radial Split-Skirt Chains × 4 bones (`32 bones`):** `Skirt_F_L_01..04`, `Skirt_F_R_01..04`, `Skirt_FL_01..04`, `Skirt_FR_01..04`, `Skirt_BL_01..04`, `Skirt_BR_01..04`, `Skirt_B_L_01..04`, `Skirt_B_R_01..04`. Split left/right straddle architecture allows wide horseback and side-saddle leg splay without center-seam stretching.
  * **3 Dorsal Cape / Mantle Chains × 4 bones (`12 bones`):** `Cape_L_01..04`, `Cape_C_01..04`, `Cape_R_01..04` parented to `UpperChest`.
* **Attachment Sockets (`Marker3D` / Bone Attachments):** `HairRoot` (`Head`), `HeadpieceSocket` (`Head`), `WeaponGrip_R` (`RightHand`), `WeaponGrip_L` (`LeftHand`), `BackHolster` (`UpperChest`), `PelvisSaddleAnchor` (`Hips`).

### 2.3 Canonical 42 BlendShapes & Cranium Seam Lock (Frozen Master Rig)
`bootstrap_canonical_princess.py` generates **42** smooth radial-basis / anatomical lattice Shape Keys validated for zero self-intersection across extreme combinations (`base_princess.glb` SHA-256: `C310044C27F52B6295A27B16997FAE0A93624811C4F38FF26E84CC82942C215B`):
1. **12 Body Volume & Orthogonal Macro Morphs:**
   * 4 Master Orthogonal Macro Morphs: `Body_Muscle_Mass`, `Body_Fat_Mass`, `Body_Frame_Stocky`, `Body_Frame_Slender` (paired with `PrincessAppearance` constant-height `set_bone_rest()` skeletal repartitioning).
   * 8 Fine Body Sculpt Morphs: `Body_Bust_Size`, `Body_Waist_Taper`, `Body_Waist_Fullness`, `Body_Hip_Width`, `Body_Glute_Volume`, `Body_Thigh_Fullness`, `Body_Shoulder_Width`, `Body_Arm_Tone`.
2. **4 Face / Jaw Structure Morphs:** `Face_Round`, `Face_Heart`, `Face_Oval`, `Face_Square` (from default Pointy -> Round U-jaw -> flat-bottomed sculpted Square -> slender Oval).
   * *Cranium Seam Lock:* All vertices above the temple/forehead hairline plane (`Z >= hairline_z_plane = 1.54669` in head-local space) have exact `0.0` delta across **all 42** morphs so `Hair_Scalp` caps maintain a watertight fit.
3. **24 Facial Feature & Sculpt Style Morphs:**
   * Eyes (`Eye_Size`, `Eye_Tilt_Up`, `Eye_Tilt_Down`, `Eye_Half_Lidded`, `Eye_Spacing`, `Eye_Iris_Scale`, `Eye_Lash_Volume`, plus upper/lower lid contour sculpts), Brows (`Brow_Arch`, `Brow_Tilt`, `Brow_Thick`), Noses (`Nose_Petite`, `Nose_Bridge`, `Nose_Upturned`, `Nose_Width`, `Nose_Aquiline`), and Mouths (`Mouth_Smile`, `Mouth_Width`, `Mouth_Fullness`, `Mouth_Cat`, plus expression sculpts).
4. **2 Proportional Height Compensation Morphs:** `Height_Short` (`1.48 m` torso proportion polish) and `Height_Tall` (`1.78 m` proportion polish), paired with `PrincessAppearance.gd` `set_bone_rest()` scaling + **per-instance `Skin.duplicate()`**.

---

## 3. Canonical UV Texture Masks & Master Anime Toon Uber-Shader

### 3.1 Canonical UV Masks (`Sprint 0.2` + `Milestone 1` — `bake_canonical_uv_masks.py`)
All **12** canonical linear masks & atlases live in `assets/characters/princess_base/masks/` (`2048×2048`, plus `1024×1024` for iris) and import as **uncompressed / lossless linear (`compress/mode = 0`, `hdr_compression = 0`, `detect_3d/compress_to = 0`)** data textures (the 6 core masks below plus `tex_body_clean_skin.png`, `tex_face_features_atlas.png`, `tex_lip_detail_rgba.png`, `tex_hair_strand_flow_rgba.png`, `tex_under_tops_atlas.png`, and `tex_under_bottoms_atlas.png`):
1. **Face Shadow SDF Map (`tex_face_sdf.png`):**
   * Computed by sweeping virtual directional light yaw angles $\theta \in [0^\circ, 180^\circ]$ across a smoothed anime proxy normal cage of the face, extracting clean cel-shadow contours, computing exact 2D Euclidean Signed Distance Fields per angle, and integrating into a smooth thresholdable SDF map (symmetric flip sampled in shader for $\theta \in [-180^\circ, 0^\circ]$). Eliminates nose/cheek vertex-normal shadow artifacts under dynamic track lighting.
2. **RGBA Packed Makeup & Facial Detail Mask (`tex_face_makeup_rgba.png`):**
   * `R` Channel: Soft cheek & nose-bridge blush gradient.
   * `G` Channel: Upper-lid eyeshadow + lash-line accent gradient.
   * `B` Channel: Lip tint gradient (inner-to-outer feather).
   * `A` Channel: Crisp procedural freckle field + beauty-mark mask (thresholded via `freckle_density` and `mole_selector` uniforms).
3. **7-Zone Body Occlusion ID Mask (`tex_body_zones_mask.png`):**
   * Quantized integer zone IDs (`Nearest` filter, zero mip-bleed with 8 px UV island dilation) encoding the 7 anatomical culling regions so garments hide covered skin in the fragment/discard pass without slicing base meshes:
     * `Zone 1`: Torso Upper (Bust / Sternum / Upper Back)
     * `Zone 2`: Torso Lower (Waist / Abdomen)
     * `Zone 3`: Pelvis / Hips / Glutes
     * `Zone 4`: Upper Arms & Shoulders
     * `Zone 5`: Forearms & Wrists
     * `Zone 6`: Thighs & Knees
     * `Zone 7`: Shins, Ankles & Feet (`Zone 0` = Head/Neck/Hands, never auto-culled by standard body armor).
4. **Modesty Skin-Tint Mask (`tex_body_skin_mask.png`):**
   * Companion `2048×2048` linear grayscale mask (`1.0` = exposed tintable skin, `0.0` = untinted white modesty camisole/boyshorts with a `2.5 mm` anti-aliased feather) so skin-tone swatches tint only skin without discoloring the base undergarments.
5. **RGBA Jewel-Iris Mask (`tex_iris_mask_rgba.png`):**
   * `1024×1024` linear RGBA mask on `mat_eye_iris` UVs (`R` dual-gradient crescent, `G` pupil + limbal ring, `B` crystalline rays/star ring, `A` catchlight overlay) driving `res://shaders/anime_eye_iris.gdshader` across 4 selectable iris styles (`Classic Royal`, `Starry Sparkle`, `Cat-Slit`, `Soft Blossom`).
6. **RGBA 4-Style Vector Eyebrow Mask (`tex_brow_styles_rgba.png`):**
   * `2048×2048` linear RGBA mask on `UV0_Face` (`R` Classic Royal Arch, `G` Thick & Short Cute, `B` Delicate High Arch, `A` Straight Confident) driving both `anime_toon_uber.gdshader` and the transparent stencil-read pass `anime_eye_brow_stencil.gdshader`.

### 3.2 Master Anime Toon Uber-Shader & Forward+ Stencil Pipeline
* **`res://shaders/anime_toon_uber.gdshader`:**
  * Two-band cel ramp with crisp terminator width, rim-light fresnel gated by shadow mask, matcap metallic specular for plate armor/weapons, 3-channel RGB palette recoloring (`primary_color`, `secondary_color`, `trim_color`), optional backlit wing membrane/pinion translucency (`wing_translucency_strength` driven by packed thickness mask for Pegasus/Griffin/Wyvern/Dragon wings), Face SDF lighting branch (`is_face_sdf = true`), RGBA makeup compositing, and bitmask `hidden_body_zones` (`uint` bitmask `0..127`) `discard` branch.
  * Inverted-hull back-face outline pass driven by vertex-color tangent-smoothed normals and camera-distance width clamping.
* **Opaque-Pass Dithered Sightline Cutaway (Track Arches, Suspended Beams & Canopies):**
  * Track prop shaders implement an opaque-pass screen-space Interleaved-Gradient-Noise / Bayer `discard` inside the tapered capsule between `CAMERA_POSITION_WORLD` and the active player `RacerEntity`. Overhead gate lintels, bridges, and forest crowns soften cleanly during tight aerial banks without transparent-pass sorting overhead or stencil conflicts.
* **Forward+ Stencil Brow/Eye-Through-Hair Rule (`res://shaders/anime_eye_brow_stencil.gdshader`):**
  * In Godot 4.6's Forward+ renderer, materials that **read** the stencil buffer cannot execute in the opaque pass.
  * `Hair_Bangs` runs in the opaque pass and **writes** stencil reference `1`.
  * A lightweight duplicate brow/upper-lash overlay surface uses `anime_eye_brow_stencil.gdshader` queued in the **transparent pass** (`render_mode blend_mix, depth_draw_never, depth_test_disabled` + `stencil_mode read, compare_equal, 1`) at `0.30` alpha so expressive anime brows remain readable behind bangs without pipeline errors.
* **Unified Configurator Rendering & Lighting Parity Invariant:** All rendering techniques, shader lighting styles, directional shadow quality settings, Atmosphere presets, and fine-tuning lighting parameters (Sun Yaw/Pitch, Rim, Shade Depth, Bloom, Komorebi Dapple, Sun/Shadow Tints) MUST be driven from a single shared source of truth (`RoyalAtmosphereRig` + `GraphicsManager` + `res://shaders/anime_toon_uber.gdshader`) so the **Princess Creator** and **Mounts Configurator** (and future Dressmaker Boutique / Armory stages) always match 1:1 with zero rendering or lighting drift.

### 3.3 Modular Couture Wardrobe, 6 Fabric Material Classes & Per-Piece 3-Channel Player Color Architecture
* **Neutral Packed Couture Atlas Invariant (`res://assets/characters/garments/textures/`):**
  * All 5 canonical `2048×2048` linear lossless couture atlases (`tex_couture_filigree_lace_rgba.png`, `tex_couture_ilm_ao_rgba.png`, `tex_couture_brocade_normal.png`, `tex_couture_drape_normal.png`, `tex_couture_drape_ao.png`) store **strictly neutral linear masks, tangent normals, and curvature/AO (`0` hardcoded diffuse colors)**. Every garment and accessory is recolored at runtime purely via 3-channel shader uniforms (`primary_color`, `secondary_color`, `trim_color`) mapped onto `UV2` + packed filigree/damask/lace masks — never via duplicated per-color textures.
* **Per-Piece 3-Channel Player Color Invariant (`PrincessProfile` v5):**
  * Every single outfit piece and accessory across all 13 wardrobe slots (`107` items: 57 skinned garments/shoes + 50 socket hats/crowns/eyewear/earrings/bracelets/rings) exposes independent player-selectable 3-channel colors (**`1. Primary`**, **`2. Secondary`**, **`3. Trim / Gold / Gem`**).
  * Custom per-piece palettes persist **keyed by piece ID** in `PrincessProfile.wardrobe_item_palettes[item_id]` (`user://princess_profile.json` `version: 5`, backward-compatible with v4) and sync seamlessly to `wardrobe_palettes[slot_key]` so swapping pieces never loses a piece's saved colors and never leaks another piece's dye onto a newly selected garment.
  * The `Royal Persona` Character Creator (`scripts/ui/character_creator.gd`) presents all 13 wardrobe slots + base undergarments in a **`7×2` 14-Tile Visual Paperdoll Loadout** above an auto-expanding 3-column `4× MSAA` browser and keeps the **Per-Piece 3-Channel `Piece Colors` Atelier** (`Primary`, `Secondary`, `Trim` live-dot channel pills with bound `wpal_0..2` `ColorPickerButton`s, `10` flat circular dye dots with `2 px` offset gold active selection rings, live rainbow custom-picker dot, `4` dual-split harmony dots, `[ Sync All ]`, and `[ Default ]`) **always visible without scrolling** across every slot.
* **6 Couture Fabric Material Classes (`GarmentData.FabricMaterialClass` — Option B+C Hybrid):**
  1. `SILK_POPLIN (0)`: Crisp anime cel silk/poplin (`anime_toon_uber.gdshader`, satin sheen, filigree/ink gated off on clean hosiery & glossy satin court heels).
  2. `ROYAL_BROCADE (1)`: Tailored Option B woven Rose-Damask Jacquard (`tex_couture_brocade_normal.png`), high-contrast damask silk sheen, baroque filigree, and dual-band Gold/Silver MatCap on trim.
  3. `PLUSH_VELVET_DRAPE (2)`: Option C gravity-draped fold normal + crevice AO (`tex_couture_drape_normal.png`, `tex_couture_drape_ao.png`), tight grazing-angle velvet peach-fuzz rim, and starlight crystal micro-glints on arcane/celestial pieces.
  4. `SUPPLE_LEATHER (3)`: Soft satin leather with clean non-damask grain, subtle seam ink, and metallic MatCap strictly on `UV2` buckles/studs.
  5. `FORGED_PLATE_METAL (4)`: High-contrast metallic plate/crown MatCap (`use_matcap = true`) with engraved filigree highlights (gated off on chainmaille pattern meshes).
  6. `GLASS_ORGANZA_LACE (5)`: Dedicated noise-free translucent shader (`res://shaders/anime_cloth_translucent.gdshader`, `blend_mix, depth_prepass_alpha, cull_disabled`) replacing IGN screen-door dither for pearlescent glass-organza shawls/veils/handkerchief skirts/tinted lenses and scalloped Chantilly floral lace sleeves/tops/socks, synced 1:1 with `RoyalAtmosphereRig` lighting and 3-channel per-piece palettes.
* **Phase 2 Planar-DAT High-Pleat GPU Compute + Zero-Copy `Texture2DRD` Continuum Cloth Physics (`ContinuumClothLattice` + `ContinuumClothGpuSolver` + `LayeredClothPhysicsModifier3D`):** At `LOD0` (`cam_dist <= 28.0 m`, active across **all 8 racers**, `LOD0_MAX_ACTIVE_RACERS = 8`, standing or mounted, with `ContactSolverMode.PLANAR_DAT_HIGH_PLEAT` as the live production default), `ContinuumClothGpuSolver` (`res://scripts/character/continuum_cloth_gpu_solver.gd`) dispatches a single-workgroup shared-SRAM Vulkan `RenderingDevice` GLSL compute kernel (`res://shaders/continuum_cloth_dat.glsl`, `local_size_x = 256`) over `28×18` periodic/split cylindrical skirt & longcoat lattices and `20×16` dorsal mantle/cape lattices (`3` substeps × `6` graph-colored parallel Gauss-Seidel XPBD iterations on Hero racers `1..2`; `2` substeps × `4` iterations on racers `3..8`). All active racers batch into 2 parallel multi-SM compute lists per frame on `RenderingServer.frame_pre_draw` (Wave 1: all inner skirts; Wave 2: all outer coats/mantles reading Wave 1's settled `LiveStateBuf` directly), enforcing SIGGRAPH 2026 **Planar-DAT** (*Divide and Truncate*, `arXiv:2604.15513`) separating half-spaces against 14 morph-adaptive body capsules + 8 live anatomical mount capsules, bidirectional `VF + FV` multi-layer cloth triangles (2-level shared-SRAM BVH + column-major SIMT coalescing), non-adjacent self-collision, and `44×24` `R32F` occupancy-only sub-quad barriers, writing orthonormal `(pos, tu, tv, nrm)` frames straight into zero-copy `Texture2DRD` (`RGBA32F`) storage+sampling textures (`0.00 ms` CPU `Image.set_pixel` / `0.00 ms` CPU readback in gameplay, `~10.6 ms/frame` / `94 FPS` for 8 full 13-slot racers on Vulkan Forward+, `0.00000 mm` calm idle sleep lock, and automatic CPU fallback under `--headless` Dummy CLI validators).

---

## 4. 3-Layer Hair/Cloth Physics (Phase 2 Planar-DAT GPU Compute + W3 Hybrid Continuum Solver) & Deterministic `IKModifier3D` Stack
* **Layer 1 — 14 Morph-Adaptive Body + 8 Mount Colliders & Planar-DAT Bidirectional Multi-Layer Separation:** `LayeredClothPhysicsModifier3D` (`@tool extends SkeletonModifier3D`, defaulting to `ContactSolverMode.PLANAR_DAT_HIGH_PLEAT`) builds 14 real-time body capsules/spheres (`Pelvis_Core`, `Waist_Spine`, `Ribcage_Chest`, `Bust_L/R`, `Glutes_Rear`, `Thigh_L/R`, `Calf_L/R`, `UpperArm_L/R`, `Forearm_L/R`) scaled directly from `PrincessProfile` morphs (`height`, `stocky_slender`, `fat_mass`, `Body_Bust_Size`, `Body_Hip_Width`, `Body_Glute_Volume`, `Body_Thigh_Fullness`) plus 8 live galloping mount/saddle capsules when mounted (`MountCharacter._sync_rider_collision_envelope()`), building linearized Planar-DAT separating half-spaces (`lambda = 1.0` body/mount, bidirectional `VF + FV` skirt-coat triangles, midpoint self-collision) truncated via 2-pass POCS (`gamma_r = 0.90`, zero artificial tangential friction) and finalized by curved-manifold `FV -> VF` contact polish.
* **Layer 2 — 6-Material Continuum Wave Presets & Live Editor/Creator Tuning (`ClothMaterialPhysicsConfig`):** All 6 `FabricMaterialClass` types (`Silk Poplin` Alt 3 pennant & tight leg-wrap, `Royal Brocade` Alt 1 tailored couture, `Plush Velvet Drape` Alt 4 heavy viscous swells, `Supple Leather` Alt 1 sleek duster, `Forged Plate Metal` rigid articulated tassets, `Glass Organza & Lace` Alt 2+3 airy gossamer loft) read live continuum wave parameters (`mass_density`, `drag_coeff`, `lift_coeff`, `bend_compliance`, `wave_k`, `wave_omega`, `vortex_amp`, `multi_harmonic`, `spanwise_twist`, `hem_ripple_amp`, `hem_flute_count`, `max_elev_deg`, `lattice_res_tier`) from `res://data/physics/cloth_material_physics_config.tres` (`@tool Resource`), tunable live in the Godot Inspector and in-game via the unified right-side `[ Studio ▾ → Wind & Cloth ]` drawer (including 6 curated `ClothMaterialPhysicsConfig` presets: `Royal Couture`, `Anime Sakuga`, `Crisp Duelist`, `Gossamer Float`, `Ceremonial Drape`, and `Storm Valkyrie`).
* **Layer 3 — 3D Wind Vector Controller & Tamed Hair Wind:** `AerodynamicPhysicsController` exposes `set_wind_vector(strength_mps, horiz_deg, vert_deg)` (`0–28 m/s`, `-180°..+180°`, `-45°..+45°`) with smooth `0.28 s` air-inertia filtering (snapping cleanly to `0.0000` when calm), tamed downward-back hair `SpringBoneSimulator3D` clamping (`0` 90° horizontal hair antennas), and backward-compatible `set_wind_preset` / `set_forward_speed` wrappers for automated harnesses and Sky-Cup wingbeat downdrafts.
* **Godot 4.6 `IKModifier3D` Stack (Execution Order on `Skeleton3D`):**
  1. Pelvis saddle-anchor attachment + `Skeleton3D.motion_scale` compensation for `1.48 m – 1.78 m` riders (plus forward dive/wingbeat torso lean offset in Sky Races).
  2. `TwoBoneIK3D` (Left/Right Legs → Stirrup targets, dynamically widened by skirt fullness / side-saddle mode).
  3. `TwoBoneIK3D` (Left Hand → Reins target; Right Hand → Lance/Weapon aim target during charge/swing).
  4. `BoneTwistDisperser3D` (Forearm & thigh roll stabilization).
  5. `LookAtModifier3D` (Head/Eyes tracking nearest rival, hazard, Wind-Bell ring, or target Prince).

### 4.1 Canonical 6-Family CC0-Derived Complex Mount Rigs (`60–96 Bones`) & `WingClearanceModifier3D`
All 10 mounts are authored in Blender 5.3 from **real upstream CC0 artist-sculpted 3D base seeds** staged in `assets/mounts/mount_base/raw_seed/` (`PROVENANCE.md` + SHA-256) with **6 distinct biological skeletons (`60–96` analytical bones + `<= 8` `SpringBoneSimulator3D` mane/tail/whisker chains)**, standardized 7-socket tack attachment (`SaddleAnchor`, `Stirrup_L/R`, `ReinBit_L/R`, `ChamfronSocket`, `PassengerSnatchAnchor`), and 4 baked **60 FPS** (`0.00°` seam) loops (`anim_idle`, `anim_move_slow`, `anim_move_fast`, `anim_signature`):
* **Family A — Equines (`60–82` bones, from CC0 Horse & Donkey/Pony seeds):**
  * `mount_pony` (`1.06 m` stocky Shetland/Cob palfrey with heavy fetlock feathering), `mount_horse` (`1.58 m` muscular Royal Courser + chamfron), and `mount_unicorn` (`1.55 m` refined Arabian with spiral horn & chin-tuft).
  * `mount_pegasus` (`1.58 m`) & `mount_alicorn` (`1.70 m`) add broadened pectoral chests + **22-bone bilateral Z-folding avian wings** (`WingShoulder → WingElbow → WingWrist → WingTip` + primary/secondary feather fan bones).
* **Family B — `mount_kirin` (Cervid Stag + Eastern Dragon Hybrid, `>= 66` bones, from CC0 Stag seed):** High-hipped stag anatomy, cloven hooves (`ToeInner/Outer`), branching antlers, 3-bone articulated barbel whiskers (`Whisker_L/R_01..03`), shoulder/dorsal scale plates, and 7-bone dragon tail with cervid pronk-gallop animations.
* **Family C — `mount_lion` (Panthera Feline Predator, `>= 66` bones, from CC0 Carnivore seed):** Supple 5-vertebra coiling feline spine (`Spine_01..05`), short broad feline skull with hinged roaring `Jaw`, digitigrade clawed paws (`ToeInner/Mid/Outer_L/R`), 8-bone S-curved tufted tail, and backward-sweeping layered Sun-Mane hood.
* **Family D — `mount_griffin` (Avian Raptor + Feline Chimera, `>= 78` bones, fused CC0 Bird/Eagle + Carnivore seeds):** Keeled avian breast, eagle skull with hinged hooked beak (`Jaw`), 4-talon grasping raptor forelegs (`Talon1..4_L/R`), 22-bone Z-folding eagle wings, and muscular feline hindquarters.
* **Family E — `mount_wyvern` (Bipedal Wing-Walking Pterosaur/Wyvern, `>= 76` bones, zero separate front legs, from CC0 Dino/Raptor + Bat-Wing seeds):** Counterbalanced 2-legged 4-talon theropod body, 5-bone serpentine S-neck, horned fanged `Jaw`, 9-bone barbed whip tail, and forelimb 5-fingered accordion-pleating bat-wings (`WingThumbClaw_L/R` + `4× 2-bone WingDigit1..4_01..02_L/R`) with authentic ground knuckle-walk perch in `anim_idle`.
* **Family F — `mount_dragon` (Hexapodal 4-Legged + 2-Winged Western Sovereign Dragon, `>= 86` bones, from CC0 Dragon seed):** Low-slung reptilian barrel chest, 4 semi-sprawling muscular 4-clawed legs, 5-bone serpentine neck, horned fanged `Jaw`, 10-bone ground-sweeping undulating tail (`Tail_01..10`), and dorsal 5-fingered accordion-pleating bat-wings.
* **Asymmetric Wall-Guard Wing Tuck (`WingClearanceModifier3D` extends `SkeletonModifier3D`):** Executes 2 lightweight Jolt curved-arc lateral probes (`left_guard`, `right_guard`) per physics step to fold **only the inside wing** beside canyon walls/pillars (fast tuck damping `11.8`, release `3.2`) and sweep both wings cleanly during high-speed dives (`fold`).
* **Pooled `WingtipWakeRibbon3D`:** Zero-allocation 32-knot dual-ribbon helical vortex trail per wingtip on LOD0 flyers (`<= 35 m`), thickening with airspeed, cloud-deck humidity, and Sky-Drift boost charge tier (Blue → Pink → Gold).

---

## 5. Deterministic Asset Pipeline & Allowed Blender MCP Scripts
All 3D assets follow `docs/AI_AGENT_ASSET_GUIDE.md`. Blender automation is strictly limited to these **7 deterministic scripts** in `tools/blender_mcp/` (resolving previous reference drift — `atlas_recolor_prep.py` is deprecated in favor of shader palette uniforms and `fit_garment_to_princess.py`):
1. `bootstrap_canonical_princess.py` — Builds `base_princess.glb` (99 bones, 42 BlendShapes, sockets) from the clean VRM/CC0 seed (`Sprint 0.1`).
2. `bake_canonical_uv_masks.py` — Bakes all 12 canonical linear facial SDF, makeup, iris, brow, lip, hair-flow, undergarment, modesty, and 7-zone body occlusion masks directly from `base_princess_cage.blend` (`Sprint 0.2` + `M1`).
3. `bootstrap_canonical_mounts.py` — Deterministically constructs all 10 canonical Ground & Sky mount rigs (`mount_base.glb` / `mount_winged_base.glb` + 6 species families, `Sprint 3.1–3.2`) from clean CC0 base seeds.
4. `clean_and_decimate.py` — Mesh repair, quad/tri budget enforcement, normal smoothing, UV island margin enforcement.
5. `fit_garment_to_princess.py` — Builds and fits all 57 concentric-shell skinned garments & shoes to `base_princess_cage.blend`, enforces BVH body clearance across morph extremes, transfers all 12 Body BlendShapes + corrective `Tuck_*` morphs, transfers humanoid + 44-bone Cloth Cage weights, and computes `hidden_body_zones` + `active_cloth_chains`.
6. `rig_accessory_chain.py` — Generates deterministic root-to-tip bone chains and skin weights for `Hair_Bangs`, `Hair_Back`, plumes, ribbons, and mount tack.
7. `bake_socket_transforms.py` — Computes and writes exact grip, holster, headpiece, eyewear, earring, wrist, ring, and saddle socket offset transforms (`socket_transforms.json`), and builds/rigs all 50 socket-attached hats & royal accessories with `*Dyn_*` spring chains.
* **Local Headless & Visual Parity Toolchain:**
  * Headless Blender CLI resolves to `BLENDER_BIN` (default `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe --background`, Python 3.13 + NumPy).
  * Headless Godot CLI (`godot --headless`) validates scene imports, static typing, morphs (`headless_fit_test.gd`), linear UV masks (`headless_uv_mask_audit.gd`), and 8-racer 3D flight clearance / division gating (`headless_flight_test.gd`).
  * Because `--headless` uses Godot's Dummy renderer, Forward+ AgX toon-shaded contact sheets for visual audits and Human Taste Gates are captured automatically via `res://tools/visual_render_capture.gd` running on the Vulkan Forward+ driver (`godot --rendering-driver vulkan ... -- --quit-after-capture`).

---

## 6. Core Runtime Autoloads, Polymorphic `RacerEntity` & `FlightCamera3D`
* **Autoloads (`res://scripts/autoloads/`):**
  * `graphics_manager.gd`: Quality presets, AgX environment, distance-based `SpringBoneSimulator3D` (`35 m`) and Flying Mount mesh/wake LOD (`30 m`) throttling, Shader Baker pre-warm.
  * `wardrobe_db.gd`: Scans and validates `.tres` items (`HairModuleData`, `GarmentData`, `WeaponData`, `MountData` partitioned by `MountDomain.GROUND` vs. `MountDomain.SKY` and `MountTier.CORE` vs. `MountTier.MASTER_SOVEREIGN`, plus `TrackData`).
  * `save_manager.gd`: JSON serialization for custom Princess profiles (`user://princess_profile.json`), dual equipped mount slots (`equipped_ground_mount_id`, `equipped_flying_mount_id`), `unlocked_mounts`, `has_unlocked_flying_mount()`, `signal flying_division_unlocked(first_mount_id: StringName)`, currencies, Prince boons, and per-player flight accessibility settings (`flight_wind_assist`, `flight_steady_camera`, `flight_invert_pitch`).
  * `race_director.gd`: Strict `RaceDomain.GROUND` vs. `RaceDomain.SKY` race-entry validation (`can_enter_track()`), automatic 7-Rival Sky Mount loadout remapping for Sky Races, 3D `Curve3D` arc-length progress tracking, Wind-Bell harmonic chain state, rubber-band pacing, and Ground/Aerial Snatch Climax state machine.
* **`RacerEntity` (`CharacterBody3D` with Polymorphic `LocomotionController`):**
  * Encapsulates `LocomotionController` (`GroundLocomotionController` Jolt raycast suspension for Ground Races vs. `AerialLocomotionController` 120 Hz sub-stepped pitch-for-speed energy flight, cliff-ledge `Perched → Leap` launch, air-brake tail-flare Sky-Drifts, 8-ray curved trajectory floor look-ahead, gate-lintel ducking, tangential obstacle slide + escape climb, and `WindRoadAssist` 3D spline corridor trim that yields 100% instant authority on manual input).
  * Drives `MountRig` (`Skeleton3D` + gait/wingbeat `AnimationTree` + `WingClearanceModifier3D`), `RiderAnchor` → `PrincessRig` (`base_princess.glb` instance with local `Skin` duplicate, modular hair/garments, `SpringBoneSimulator3D`, `IKModifier3D` stack), `CombatController` (Ground & Mid-Air Dual-HP *Tumble / Swoop-Catch* and *Winded / Shallow-Glide* gauges, 2D/3D Auto-Flank hitboxes, weapon state machine), and `RacerSensorArray`.
* **Wingspan-Aware `FlightCamera3D` (`res://scripts/racing/flight_camera_3d.gd`):**
  * Samples 8 extremity markers (`WingTip_L/R`, `WingWrist_L/R`, `MountHead`, `TailTip`, `PrincessHead`, `PelvisSaddleAnchor`) to compute dynamic wingspan dolly reserve (`view_reserve`), bounded FOV breathing (`54°–66°`), pivot-isolated angular turn-rate limiting (preventing fast rolls from throwing the rider off-screen), 10-step curved-turn predictive boom elevation, and optional `Steady Horizon` (`calm`) leveling.

### 6.1 Canonical UI/UX Architecture (`docs/UI_STYLE_GUIDE.md` — `Style 1: Refined Royal Glass`)
* **Shared `Refined Royal Glass` Design System (`res://scripts/ui/royal_atelier_theme_builder.gd`, `res://scenes/ui/art/` & `res://scenes/ui/fonts/`):** All front-end menus (`Main Menu`, `Royal Persona` Character Creator, `Royal Stables` Mounts Configurator, Championship Cup Board, Pause/Settings/Confirmation modals, and Victory Podium) plus the 1P/2P In-Race Combat & Flight HUD follow `docs/UI_STYLE_GUIDE.md` (`Style 1 — Refined Royal Glass`: translucent frosted obsidian-plum glass `GLASS_PANEL_BG`, `1 px` champagne-gold hairlines, `3 px` gold-underline sub-tabs, flat circular color dots with `2 px` offset gold active rings, emerald glass primary CTAs, heraldic crests/icons, real `4× MSAA` 3D portrait cards, `Cinzel-Bold` titles + sentence-case `Nunito-SemiBold` UI labels, and explicit 4-state keyboard/gamepad focus chains).
* **Unified Stage-First Asymmetric Shell (`66.5%` Live 3D Stage / `33.5%` Glass Chrome):** `Main Menu` pairs the winged royal crest + frosted glass navigation card + live `SaveManager` Companion Mount Bay glass badges with a quiet single-row top-right Stage Bar (`[ World ▾ | Graphics ▾ | Hide ]`) and bottom-center glass nameplate capsule. `Royal Persona` and `Royal Stables` share an identical symmetric shell (`RoyalAtelierThemeBuilder.build_unified_top_nav`: `[ ← Back ] + [ Royal Persona | Royal Stables ]`, 3 gold-underline sub-tabs `Persona | Wardrobe | Armory [Soon]` and `Mount | Accessories | Armory [Soon]`, 20-step `[ ↶ Undo ]`, scoped `Randomize ▾` / `Reset ▾`, unsaved-changes confirmation modal, and dynamic `Camera3D.h_offset` optical re-centering when the right `Studio` drawer opens).
* **1:1 Shared `Studio ▾` (`Lighting | Wind & Cloth | Graphics`) Parity Across Configurators:** Both **`Royal Persona`** and **`Royal Stables`** bind the exact same shared `RoyalStageBackdrop` / `RoyalAtmosphereRig` + `GraphicsManager` preset list, single-row top-right Stage Bar `<Mood> ▾` dropdown, and 3-tab right-side **`Studio ▾`** drawer (`Lighting` 9 Royal Worlds + 6 cinematography sliders + Sun/Shade tint dots; `Wind & Cloth` continuous 3D Wind Vector + 6 `ClothMaterialPhysicsConfig` presets; `Graphics` quality presets + directional sun shadows + live FPS badge) — never duplicating or diverging lighting, wind, or stage controls per configurator.

---

## 7. Multi-Agent Studio Orchestration & Quality Gates
* **Studio Configuration (`.agents/plugins/princess-studio/`):**
  * **Director & Coordinator (`Gemini Carbon (High)`):** Context-slices reference art and architecture into compact briefs, manages `/swarm` task routing, and drives interactive **Human Taste Gates** (Gate 0 on `base_princess.glb` + UV masks prior to Master Skeleton Freeze; Gate 1 on modular hair + Milestone 1 Character Creator playtest; Gate 2 on `mount_winged_base.glb` across `Pegasus`, `Griffin`, `Wyvern`, and `Dragon` prior to Wave 4 Sky-Cup track integration).
  * **Workhorse Agents (`Neon (Medium)` — `godot-workhorse`, `tech-art-workhorse`):** Author GDScript, Forward+ shaders, UI scenes, and deterministic `tools/blender_mcp/*.py` pipelines with mandatory headless validation before handoff.
  * **Sprint Technical Reviewer (`Neon (Extra High)` — `sprint-reviewer`):** Performs static-typing, `Skin.duplicate()`, Forward+ stencil-queue, and 8-racer frame-budget (`< 16.6 ms`) diff reviews at the close of each Sprint.
  * **Independent Milestone Auditor (`Claude Opus 5.5 (High)` — `milestone-auditor`):** Runs once per completed Milestone in isolated cold context to re-verify all headless tests, exit criteria, and visual parity contact sheets before playtest release.
