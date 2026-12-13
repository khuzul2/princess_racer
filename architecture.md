# Technical Architecture — Princess Combat Racer

## 1. Engine Stack & Frame Budget
* **Engine:** Godot 4.6+ (`4.7-stable` active local CLI, `Forward+` Clustered Renderer).
* **Physics:** Built-in **Jolt Physics 3D** (deterministic constraint solver, high-speed CCD for mounted lances/projectiles, zero ragdoll explosion).
* **Color Pipeline:** Linear rendering with **AgX** tonemapping + cel-shaded anime post-grade; MSAA 4x + FXAA fallback managed by `res://scripts/autoloads/graphics_manager.gd`.
* **VRM Ecosystem:** `godot-vrm` (`addons/vrm/` + companion `addons/Godot-MToon-Shader/` importer dependency; all runtime materials re-bound to `res://shaders/anime_toon_uber.gdshader`) for VRM 1.0 humanoid bone mapping, spring-bone metadata interop, and expression bindings.
* **Target Performance:** Locked **60 FPS (`16.6 ms` frame budget)** on mid-range desktop GPUs with **8 simultaneous mounted Princess racers**, active track mobs, and combat VFX.
  * Per-Racer Geometry Budget (Princess + Garment + Hair + Mount + Weapon): `<= 38,000 triangles` at LOD0 (`base_princess.glb` target: `14,000–16,000 quads` / `~28k–32k tris` before body-zone culling; visible body + outfit `<= 22k tris`).
  * Per-Racer Active Physics Bones: `<= 28` simulated spring joints (`SpringBoneSimulator3D`) at LOD0; disabled beyond `35 m` by `GraphicsManager`.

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

### 2.3 Canonical 19 BlendShapes & Cranium Seam Lock
`bootstrap_canonical_princess.py` generates 19 smooth radial-basis / anatomical lattice Shape Keys validated for zero self-intersection across extreme combinations:
1. **7 Body Volume Morphs:** `Body_Bust_Size`, `Body_Waist_Taper`, `Body_Hip_Width`, `Body_Glute_Volume`, `Body_Thigh_Fullness`, `Body_Shoulder_Width`, `Body_Arm_Tone`.
2. **4 Face Structure Morphs:** `Face_Round`, `Face_Heart`, `Face_Oval`, `Face_Square`.
   * *Cranium Seam Lock:* All vertices above the temple/forehead hairline plane (`Z >= hairline_z_plane` in head-local space) have exact `0.0` delta across all 4 `Face_*` morphs so `Hair_Scalp` caps maintain a watertight fit.
3. **6 Eye Shape Morphs:** `Eye_Size`, `Eye_Tilt_Up`, `Eye_Tilt_Down`, `Eye_Spacing`, `Eye_Iris_Scale`, `Eye_Lash_Volume`.
4. **2 Proportional Height Compensation Morphs:** `Height_Short` (`1.48 m` head/hand proportion polish) and `Height_Tall` (`1.78 m` proportion polish), paired with `PrincessAppearance.gd` bone-rest scaling + **per-instance `Skin.duplicate()`** `set_bind_pose()` updates.

---

## 3. Canonical UV Texture Masks & Master Anime Toon Uber-Shader

### 3.1 Canonical UV Masks (`Sprint 0.2` — `bake_canonical_uv_masks.py`)
All three canonical masks live in `assets/characters/princess_base/masks/` at `2048×2048` PNG, imported as **uncompressed / lossless linear (`srgb = disable`)** data textures:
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

### 3.2 Master Anime Toon Uber-Shader & Forward+ Stencil Pipeline
* **`res://shaders/anime_toon_uber.gdshader`:**
  * Two-band cel ramp with crisp terminator width, rim-light fresnel gated by shadow mask, matcap metallic specular for plate armor/weapons, 3-channel RGB palette recoloring (`primary_color`, `secondary_color`, `trim_color`), Face SDF lighting branch (`is_face_sdf = true`), RGBA makeup compositing, and bitmask `hidden_body_zones` (`uint` bitmask `0..127`) `discard` branch.
  * Inverted-hull back-face outline pass driven by vertex-color tangent-smoothed normals and camera-distance width clamping.
* **Forward+ Stencil Brow/Eye-Through-Hair Rule (`res://shaders/anime_eye_brow_stencil.gdshader`):**
  * In Godot 4.6's Forward+ renderer, materials that **read** the stencil buffer cannot execute in the opaque pass.
  * `Hair_Bangs` runs in the opaque pass and **writes** stencil reference `1`.
  * A lightweight duplicate brow/upper-lash overlay surface uses `anime_eye_brow_stencil.gdshader` queued in the **transparent pass** (`render_mode blend_mix, depth_draw_never, depth_test_disabled` + `stencil_mode read, compare_equal, 1`) at `0.30` alpha so expressive anime brows remain readable behind bangs without pipeline errors.

---

## 4. 3-Layer Hair/Cloth Physics & Deterministic `IKModifier3D` Stack
* **Layer 1 — Collision Guard:** `SpringBoneCollisionCapsule3D` volumes attached to `Head`, `Neck`, `UpperChest`, `Hips`, `UpperLeg_L/R`, and the Mount's `Saddle/Neck` bones.
* **Layer 2 — Canonical Cloth Cage & Hair Springs:** `SpringBoneSimulator3D` drives the 3-slot modular hair (`Hair_Scalp` static cap; `Hair_Bangs` and `Hair_Back` spring chains) and active subset of the 44 Cloth Cage bones based on equipped garment flags.
* **Layer 3 — Aerodynamic Velocity Injection:** `RacerEntity` injects mount world velocity + lateral drift vector as external wind/inertia gravity bias into `SpringBoneSimulator3D` each physics frame.
* **Godot 4.6 `IKModifier3D` Stack (Execution Order on `Skeleton3D`):**
  1. Pelvis saddle-anchor attachment + `Skeleton3D.motion_scale` compensation for `1.48 m – 1.78 m` riders.
  2. `TwoBoneIK3D` (Left/Right Legs → Stirrup targets, dynamically widened by skirt fullness / side-saddle mode).
  3. `TwoBoneIK3D` (Left Hand → Reins target; Right Hand → Lance/Weapon aim target during charge/swing).
  4. `BoneTwistDisperser3D` (Forearm & thigh roll stabilization).
  5. `LookAtModifier3D` (Head/Eyes tracking nearest rival, hazard, or target Prince).

---

## 5. Deterministic Asset Pipeline & Allowed Blender MCP Scripts
All 3D assets follow `docs/AI_AGENT_ASSET_GUIDE.md`. Blender automation is strictly limited to these **6 deterministic scripts** in `tools/blender_mcp/` (resolving previous reference drift — `atlas_recolor_prep.py` is deprecated in favor of shader palette uniforms and `fit_garment_to_princess.py`):
1. `bootstrap_canonical_princess.py` — Builds `base_princess.glb` (99 bones, 19 BlendShapes, sockets) from the clean VRM/CC0 seed (`Sprint 0.1`).
2. `bake_canonical_uv_masks.py` — Bakes `tex_face_sdf.png`, `tex_face_makeup_rgba.png`, and `tex_body_zones_mask.png` directly from `base_princess_cage.blend` (`Sprint 0.2`).
3. `clean_and_decimate.py` — Mesh repair, quad/tri budget enforcement, normal smoothing, UV island margin enforcement.
4. `fit_garment_to_princess.py` — Fits generated outfits/armor to `base_princess_cage.blend`, transfers the 7 body-volume BlendShapes, transfers bone weights from humanoid + 44-bone Cloth Cage, and computes `hidden_body_zones`.
5. `rig_accessory_chain.py` — Generates deterministic root-to-tip bone chains and skin weights for `Hair_Bangs`, `Hair_Back`, plumes, ribbons, and mount tack.
6. `bake_socket_transforms.py` — Computes and writes exact grip, holster, headpiece, and saddle offset transforms.
* **Local Headless & Visual Parity Toolchain:**
  * Headless Blender CLI resolves to `BLENDER_BIN` (default `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe --background`, Python 3.13 + NumPy).
  * Headless Godot CLI (`godot --headless`) validates scene imports, static typing, morphs (`headless_fit_test.gd`), and linear UV masks (`headless_uv_mask_audit.gd`).
  * Because `--headless` uses Godot's Dummy renderer, Forward+ AgX toon-shaded contact sheets for visual audits and Human Taste Gates are captured automatically via `res://tools/visual_render_capture.gd` running on the Vulkan Forward+ driver (`godot --rendering-driver vulkan ... -- --quit-after-capture`).

---

## 6. Core Runtime Autoloads & `RacerEntity` Scene Graph
* **Autoloads (`res://scripts/autoloads/`):**
  * `graphics_manager.gd`: Quality presets, AgX environment, distance-based `SpringBoneSimulator3D` LOD throttling, Shader Baker pre-warm.
  * `wardrobe_db.gd`: Scans and validates `.tres` items (`HairModuleData`, `GarmentData`, `WeaponData`, `MountData`).
  * `save_manager.gd`: JSON serialization for custom Princess profiles (`user://princess_profile.json`), currency, unlocked boons, and wardrobe.
  * `race_director.gd`: Spline progress tracking, rubber-band pacing, rival AI director, and Snatch Climax state machine.
* **`RacerEntity` (`CharacterBody3D` / Custom Jolt Raycast-Suspension Vehicle Controller):**
  * Encapsulates `MountRig` (`Skeleton3D` + gait `AnimationTree`), `RiderAnchor` → `PrincessRig` (`base_princess.glb` instance with local `Skin` duplicate, modular hair/garments, `SpringBoneSimulator3D`, `IKModifier3D` stack), `CombatController` (Dual-HP *Tumble* / *Winded* gauges, hitboxes, weapon state machine), and `RacerSensorArray`.

---

## 7. Multi-Agent Studio Orchestration & Quality Gates
* **Studio Configuration (`.agents/plugins/princess-studio/`):**
  * **Director & Coordinator (`Gemini Carbon (High)`):** Context-slices reference art and architecture into compact briefs, manages `/swarm` task routing, and drives interactive **Human Taste Gates** (Gate 0 on `base_princess.glb` + UV masks prior to Master Skeleton Freeze; Gate 1 on modular hair + Milestone 1 Character Creator playtest).
  * **Workhorse Agents (`Neon (Medium)` — `godot-workhorse`, `tech-art-workhorse`):** Author GDScript, Forward+ shaders, UI scenes, and deterministic `tools/blender_mcp/*.py` pipelines with mandatory headless validation before handoff.
  * **Sprint Technical Reviewer (`Neon (Extra High)` — `sprint-reviewer`):** Performs static-typing, `Skin.duplicate()`, Forward+ stencil-queue, and 8-racer frame-budget (`< 16.6 ms`) diff reviews at the close of each Sprint.
  * **Independent Milestone Auditor (`Claude Opus 5.5 (High)` — `milestone-auditor`):** Runs once per completed Milestone in isolated cold context to re-verify all headless tests, exit criteria, and visual parity contact sheets before playtest release.
