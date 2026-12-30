# AI Agent 3D & Texture Asset Production Guide

## 1. Sourcing Gate & Asset Classification
Every 3D asset and texture mask in **Princess Combat Racer** belongs to one of three sourcing tiers. Agents MUST verify the tier before invoking any tool:

| Asset Class | Examples | Authorized Pipeline | Prohibited Actions |
| :--- | :--- | :--- | :--- |
| **Tier 0: Canonical Base Rigs & UV Masks** | `base_princess.glb`, `tex_face_sdf.png`, `tex_face_makeup_rgba.png`, `tex_body_zones_mask.png`, `mount_base.glb`, `mount_winged_base.glb` | **Deterministic Seed Bootstrap (`Milestone 0` / `Sprint 3.1` / `Sprint 9.2`):** Clean open-licensed VRM 1.0 / CC0 base seeds → `bootstrap_canonical_princess.py` / `bootstrap_canonical_mounts.py` → `bake_canonical_uv_masks.py` → `headless_fit_test.gd`, `headless_uv_mask_audit.gd` & `headless_mount_audit.gd` | **NEVER** use freehand LLM vertex sculpting for base rigs, and **NEVER** Tripo MCP / image-to-3D meshes for the princess. Mounts may start from a Tripo seed made from references approved at Gate A (§4). |
| **Tier 1: Deforming Wardrobe & Modular Hair** | `Hair_Scalp`, `Hair_Bangs`, `Hair_Back`, Light/Medium/Heavy dresses & armor | Flat-lit Reference Render → Tripo MCP (or clean modular base) → `clean_and_decimate.py` → `fit_garment_to_princess.py` (garments) OR `rig_accessory_chain.py` (hair/plumes) → `anime_import_postprocess.gd` | Never add custom bones to `base_princess.glb`; never modify canonical base UVs. |
| **Tier 2: Rigid Weapons, Headpieces, Props, Trees & Track Kits** | Lances, fans, bows, tiaras, stuffed dummies, stalls, cottages, bridges, arches, trees, environment props | Flat-lit Nano-Banana Studio Sheet → Tripo MCP (`delight=true, texture=true`) + Blender 5.3 → `clean_and_decimate.py --bake-outline-colors` → `bake_socket_transforms.py` / `.glb` kit binder → `anime_toon_uber.gdshader` + `anime_toon_outline.gdshader` (track-kit architecture, props and trees: `stylized_pbr_environment.gdshader`, no outlines) → `asset-step-auditor` parity gate | **NEVER** assemble props, buildings, bridges, or trees from GDScript `BoxMesh`/`CylinderMesh`/`SphereMesh` primitives; never ship flat procedural math textures in place of 2K painted + normal-mapped surfaces; never bake directional shadows into diffuse albedo textures. |

### 1.1 First-Iteration AAA Production Quality Mandate (Zero Greyboxes / Zero Placeholders)
**Princess Combat Racer** targets flagship quality from Iteration 1 across **models, textures, animations, materials, lighting, environments, and overall motion look & feel**:
* **No Greybox / Blockout Passes:** Never build a "greybox v1" with intention to "art-pass it later". Every new weapon, prop, architectural piece, foliage tree/hedgerow, and track surface must launch at final studio anime craft matching `docs/reference_art/` and the `Royal Persona` / `Royal Stables` Creator stage.
* **Environment & Track Surface Minimum Bar:** Terrain and track ribbons must use `2048×2048` seamless hand-painted anime albedo + derived linear Normal and Height/AO maps with height-crevice splat blending, dense multi-species 3D botanical `MultiMesh` clusters, 360° painted anime panoramic sky vistas, 3-point Key/Fill/Rim lighting, and camera-mounted `anime_screen_crease.gdshader` inner calligraphy.
* **Mandatory Pre-Human `asset-step-auditor` Sign-Off:** Every Tier 1 and Tier 2 `.glb` asset AND every assembled 3D environment scene must pass independent `asset-step-auditor` multi-angle visual inspection (`>= 9.0/10` across silhouette, texture richness, linework, lighting, and reference/Creator parity) before being presented to the human.

---

## 2. Phase 0A — Autonomous Base Princess Creation Contract (`Sprint 0.1`)

### 2.1 Seed Input Requirements
Place or generate via headless CLI template an open-licensed **CC0 / VRM 1.0 neutral A-pose anime female base mesh** at `assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm` meeting these pre-flight checks:
* Clean quad-dominant topology (`14,000–16,000 quads`), manifold watertight limbs, separate eye/iris/highlight/brow/lash/inner-mouth geometry, and non-overlapping symmetric UVs (`mat_face` on `UV0_Face`, `mat_body` on `UV0_Body`).
* Neutral standing height normalized to `1.63 m` (`+Y` up, `-Z` forward in Godot export convention), arms in 35° A-pose for clean shoulder deformation under mounted rein/weapon IK.

### 2.2 What `tools/blender_mcp/bootstrap_canonical_princess.py` Executes
Running:
```bash
blender --background --python-exit-code 1 --python tools/blender_mcp/bootstrap_canonical_princess.py -- \
  --seed assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm \
  --out-blend assets/characters/princess_base/base_princess_cage.blend \
  --out-glb assets/characters/princess_base/base_princess.glb
```
deterministically performs 6 reproducible steps:
1. **Skeleton Normalization (55 Core Bones):** Maps and renames all humanoid, eye, jaw, and finger bones to exact VRM 1.0 / Godot `SkeletonProfileHumanoid` names with zeroed roll drift and unit scale (`1.0, 1.0, 1.0`).
2. **Canonical Cloth Cage Injection (+44 Bones = 99 Total Bones):** Procedurally generates 8 radial 4-bone split-skirt chains (`Skirt_F_L`, `Skirt_F_R`, `Skirt_FL`, `Skirt_FR`, `Skirt_BL`, `Skirt_BR`, `Skirt_B_L`, `Skirt_B_R`) around the pelvis perimeter and 3 dorsal 4-bone cape chains (`Cape_L`, `Cape_C`, `Cape_R`) off `UpperChest`, plus a hidden reference `ClothTransferCage` mesh inside `base_princess_cage.blend` pre-weighted to those 44 bones for instant garment weight transfer.
3. **Socket Marker Creation:** Creates exact attachment empties (`HairRoot`, `HeadpieceSocket`, `WeaponGrip_R`, `WeaponGrip_L`, `BackHolster`, `PelvisSaddleAnchor`).
4. **42 Parametric Shape Keys Generation:**
   * Applies smooth anatomical radial-basis / lattice deform fields calibrated against `docs/reference_art/01_characters_and_outfits/02_base_body_types_lineup.jpg`, `03_body_morph_targets_front_back.jpg`, and `04_princess_portraits_diversity_grid.jpg` to create the **12 Body**, **4 Face/Jaw**, **24 Facial Feature**, and **2 Height** BlendShapes (listed in `architecture.md` §2.3).
   * **Cranium Seam Freeze:** Multiplies all `Face_Round`, `Face_Heart`, `Face_Oval`, and `Face_Square` vertex deltas (and those of every other morph) by a smoothstep mask that clamps to `0.0` at and above the forehead/temple hairline plane so modular `Hair_Scalp` meshes never gap or intersect.
5. **Tangent-Smoothed Outline Normals:** Computes averaged smooth normals and bakes view-safe outline expansion vectors into `COLOR` (RGB) and outline thickness mask into `COLOR.a` (thinning outlines on inner lips, nostrils, and eyelids).
6. **GLB Export & Audit Manifest:** Exports `base_princess.glb` (with morph targets, tangents, vertex colors, and 99 bones) alongside `base_princess_manifest.json` (bone count, polycount, AABB height, BlendShape bounds).

---

## 3. Phase 0B — Canonical UV Texture Masks Generation Contract (`Sprint 0.2`)

### 3.1 Why Masks Are Baked Directly from `base_princess_cage.blend`
Hand-painting or AI-diffusing UV masks causes seam mismatches against the actual face and body UV islands. `tools/blender_mcp/bake_canonical_uv_masks.py` derives every pixel mathematically from the frozen 3D landmarks and UV islands of `base_princess_cage.blend`.

Running:
```bash
blender --background assets/characters/princess_base/base_princess_cage.blend \
  --python-exit-code 1 --python tools/blender_mcp/bake_canonical_uv_masks.py -- \
  --out-dir assets/characters/princess_base/masks/ --resolution 2048
```
produces the 12 canonical linear masks and atlases listed in `architecture.md` §3.1. The three that everything else depends on:

1. **`tex_face_sdf.png` (Face Shadow SDF Map):**
   * Constructs an analytic anime "virtual spheroid + nose-bridge wedge" normal proxy fitted to the head mesh landmarks (`Eye_L`, `Eye_R`, `NoseTip`, `Chin`, `Cheek_L/R`).
   * Renders 32 yaw light steps $\theta_k \in [0^\circ, 180^\circ]$ in UV space, computes exact 2D Euclidean Signed Distance Fields (`scipy.ndimage.distance_transform_edt` / jump-flood pass) per keyframe, and integrates the normalized threshold ramp into a noise-free, bilaterally symmetric SDF map with 16 px UV seam padding.
2. **`tex_face_makeup_rgba.png` (Packed RGBA Makeup & Detail Mask):**
   * Projects 3D anatomical landmark falloff ellipsoids directly onto `UV0_Face`:
     * **`R` (Blush):** Gaussian elliptical falloff centered below `Cheek_L` / `Cheek_R` + subtle nose-bridge dust.
     * **`G` (Eyeshadow & Upper Lash Accent):** Geodesic UV band hugging the upper eyelid crease loop.
     * **`B` (Lip Tint):** Geodesic distance falloff from the inner lip seam to the vermilion border.
     * **`A` (Freckles & Beauty Marks):** Deterministic Poisson-disc micro-dots across the malar/nose bridge zone (`values 0.15..0.85`) plus discrete high-value (`0.95..1.0`) beauty-mark stamps under left eye and lower lip corner for shader thresholding.
3. **`tex_body_zones_mask.png` (7-Zone Body Occlusion ID Map):**
   * Classifies every triangle on `UV0_Body` using deterministic bone-weight dominance + anatomical planes into integer zones `0..7` (`0` = Head/Neck/Hands; `1` = Upper Torso; `2` = Lower Torso; `3` = Pelvis/Hips; `4` = Upper Arms; `5` = Forearms; `6` = Thighs; `7` = Shins/Feet).
   * Rasterizes exact quantized zone IDs (`ID * 32` step encoding) with 8 px nearest-neighbor UV island dilation and **zero bilinear filtering** so `hidden_body_zones` bitmask culling leaves crisp, gap-free garment boundaries.

### 3.2 Headless UV Mask Verification (`res://tools/headless_uv_mask_audit.gd`)
Before Sprint 0.2 can close, agents must run:
```bash
godot --headless --script res://tools/headless_uv_mask_audit.gd
```
which asserts:
* All 12 masks and atlases exist at their expected size and import as **Linear / Uncompressed** (no sRGB gamma curve distortion on SDF or Zone IDs).
* `tex_face_sdf.png` maintains $< 1.5\%$ bilateral asymmetry error and smooth monotonic shadow sweeps from $-90^\circ$ to $+90^\circ$ yaw.
* `tex_body_zones_mask.png` contains only the 8 valid quantized zone values (`0..7`) with zero blurred intermediate edge pixels inside active UV islands.

---

## 4. Mandatory Hard-Gated Video-Audited 3D Modeling & Animation Pipeline (Enforced V6 Studio Standard)

The gates themselves are defined in `docs/QUALITY_GATES.md`, which wins if the two differ. This section says how to work through them.

Whenever creating or overhauling a 3D creature/mount, garment, or animated prop, agents MUST obey the **3 Hard Human Gates (`Gate A` → `Gate B` → `Gate C`)** below, with **every gate preceded by an independent critique from the tool-less `asset-step-auditor`** (`tools: [read_file]` ONLY — zero access to Tripo MCP, Blender, Godot CLI, Nano Banana 3, shell commands, or file writes):

### Hard Gate A — Reference Research, Real-World Locomotion Videos & Multiview/Movement Sheets (`NO MODELING BEFORE HUMAN APPROVAL`)
1. **Anatomical & Locomotion Video Research:** Gather real-world species anatomy references AND real-world locomotion video/kinematic breakdowns (e.g., feline lateral walk, 2-beat diagonal trot, circular rotary gallop spinal spring; equine 4-beat transverse gallop; eagle/avian pectoralis power downstroke with upward primary-feather flex vs. flexed-wrist supracoracoideus recovery upstroke with Venetian-blind feather slotting).
2. **Nano Banana 3 (`image-generator`) Orthographic Multiview & Movement Sheets:**
   * Generate **orthographic multiview turnaround sheets** (`Front`, `True Left Profile`, `Back`, `3/4`) on flat 50% gray / pure white studio backgrounds (`0` rocks, `0` grass, `0` cast shadows), **strictly separating bare `Head/Body` sheets from modular `Mane/Fur/Tack` sheets**.
   * Generate **Nano Banana locomotion keyframe reference sheets** (`6–8` sequential poses showing footfall/wingbeat phase arrows and spine/wrist arcs).
3. **`asset-step-auditor` Reference Critique → HUMAN GATE A (`STOP`):** Have `asset-step-auditor` verify reference quality, modular separation, and biomechanical accuracy; then **STOP and present all gathered + generated references to the human**. **Do NOT invoke Tripo MCP or Blender modeling until the human approves Gate A.**

### Hard Gate B — Symmetrical 3D Model, Clean Non-Voronoi UVs, Barycentric Tack & Multi-Angle `.mp4` Video Audit (`NO ANIMATIONS BEFORE HUMAN APPROVAL`)
1. **Multiview 3D Sculpt & Quad Remesh (`Tripo MCP`):** Convert Gate-A-approved orthographic multiview sheets via `tripo_multiview_to_model` (`delight=true`) + `tripo_remesh_model` (clean quad-dominant topology; **never** rely on un-symmetrized single-view 3/4 `tripo_image_to_model` for bilateral creature bodies, and **never** splice severed multi-seed Franken-meshes).
2. **Blender 5.3 Symmetrical Refinement, Clean UVs, Welded Wings & Barycentric Tack (`tools/blender_mcp/`):**
   * Enforce **strict `X = 0` bilateral mesh symmetry** in neutral bind stance and verify the bare `Mount_Body` is **100% watertight with zero shoulder/neck cavities** underneath separate `Mount_Mane` / `Mount_Tack`.
   * **Discard raw Tripo Voronoi triangle-soup UVs and baked lighting albedos:** Unwrap clean, symmetrical, non-overlapping anatomical UV islands BEFORE baking 56-ray 3D `ILM` and 3-channel region masks (`0` polygonal patchwork triangle shards!).
   * **Welded Exterior Scapular Wing-Boss Roots, Cambered Folded Clearance & Continuous Stitched Membranes:** Wing arms must mount onto an exterior dorsal-scapular wing-boss (`0` air gap at root AND `>= +30 mm` cambered lateral clearance outside barrel/croup/hindquarters when folded or flapping — verified by exact 3D triangle-triangle intersection solver), and bat/dragon patagium membranes must stitch continuously along `Shoulder → Elbow → Wrist → Digit_4 → Ribcage Wall` (`propatagium` + `plagiopatagium` + `dactylopatagia`, `0` gaps).
   * **Species Facial Completeness (3D Keratin Beaks & Articulated Anime Draconic Jaws):** Raptors/Griffins MUST have a physically sculpted 3D hooked keratin beak (`upper rhamphotheca + separate lower mandible` with hard cere step >= `6 mm` and `mat_mount_accents` material separation — NEVER yellow vertex color painted onto a smooth body muzzle) and forward-angled supraorbital raptor eyes (`eye_normal.dot(forward) >= 0.34`). Dragons & Wyverns MUST have a true 3D split upper maxilla and hinged lower mandible bound to the `Jaw` bone (`>= 60` vertices, sculpted S-curve anime labial mouth cleft, dark oral cavity, crimson tongue, stylized ivory fangs, and `0°..22°` tear-free jaw articulation) plus deep supraorbital eye sockets.
   * **2-D `(u_span, v_chord)` Avian Feather Binding & Impossible-to-Clip Flush Heart-Girth Swept-Limb Tack:** Bind outer feather shafts (`v_chord > 0.3`) to `WingPrimary1..3_L/R`, `WingSecondary1..2_L/R`, and `WingCovert1..2_L/R`. Route `Mount_Tack` heart-girths strictly into the aft anatomical girth groove **outside the 60-frame union BVH swept volume of all 4 limbs (`+15 mm` limb clearance)** as a **flush `+2.5..4.5 mm` second-skin conformal wrap** (`0` hanging underbelly bars below `belly_z - 8 mm`!) with 100% barycentric bone weights transferred directly from `Mount_Body`.
3. **Mandatory Zero-Tolerance Automated Gates (`G23–G26` Hard `EXIT 1` Blockers Before Any Auditor Call):**
   * **`G23` (Exact 3D Triangle-Triangle Solid Wing Gate):** `0` Moller-Trumbore triangle-triangle intersections between `Wings` and (`Mount_Body` torso + hindquarters + limbs + `Mount_Tack` + clothed rider) across rest pose and all 60 frames of all 4 animation clips on all 5 flying mounts.
   * **`G24` (Exact 3D Triangle-Triangle Solid Tack/Accessory Gate):** `0` Moller-Trumbore triangle-triangle intersections between `Mount_Tack` (girth, breastplate, shabrack, saddle, flaps, stirrups, bridle/diadem) and (`Mount_Body` torso + **ALL 4/6 limbs `FrontThigh/Shin/Foot` & `RearThigh/Shin/Foot`** + neck + head + wings + clothed rider) across rest pose and all 60 frames of all 4 clips on all 10 mounts.
   * **`G25` (Turntable Frame-Lock & `anim_idle` Planted-Foot Zero-Bounce Gate):** Turntable videos MUST lock camera `pos`/`center`/`fov` at Frame 0 (`0.0000` per-frame AABB camera drift) with pose frozen at `t = 0.0` (`dt = 0` for Gate B static turntables; fixed `dt = 1/60 s` for Gate C animations), and `anim_idle` + `MountAliveModifier3D` MUST keep all ground-contact hooves/paws/talons planted within `<= 1.5 mm` of `Y = 0` across all frames (`0` whole-body `Pelvis` elevator bobbing; breathing and weight shift of the `Pelvis` up to `<= 20.0 mm` is allowed).
   * **`G26` (Facial Anatomy Completeness Gate):** Verifies `Dragon`/`Wyvern` articulated `Jaw` vertex binding (`>= 60` verts), oral cavity/fang geometry, and clean `20°` jaw-open pose, plus `Griffin` 3D cere step/hooked beak separation and supraorbital forward-lateral eye vectors.
4. **Multi-Angle `60 FPS` `.mp4` Model Turntable Videos + 16-Frame Filmstrips + Worst-Clearance Macros → `asset-step-auditor` → HUMAN GATE B (`STOP`):**
   * Render fixed-timestep `60 FPS` `4× MSAA` Vulkan Forward+ `.mp4` 360° turntable & close-up inspection videos (camera locked at Frame 0, pose frozen at `t = 0.0`) **PLUS** a **16-frame uniform filmstrip PNG (`*_filmstrip_16f.png`)** and **worst-clearance macro diagnostic sheet (`*_min_clearance_macro.png`)** for every mount.
   * Pass independent `asset-step-auditor` inspection on BOTH the `.mp4` videos and the 16-frame/macro PNGs (`>= 9.0/10` on every sub-check, `0` clipping/bounce/anatomy defects), then **STOP and present the `.mp4` model videos to the human**. **Do NOT author animations until the human approves Gate B.**

### Hard Gate C — Biomechanical Animation Authoring, Kinematic Direction Validator & Multi-Angle `.mp4` Video Audit
1. **Biomechanical 60 Hz Animation Authoring (`Blender 5.3`):** Author `Idle`, `Trot`/`Hover`, `Gallop`/`Soar`, and `Rear`/`Dive` directly against Gate A's locomotion videos and Nano Banana movement sheets.
2. **Automated Headless Kinematic Gait-Direction & 60-Frame Clipping Gate (`headless_mount_audit.gd`):**
   * **Forward-Propulsion Foot Velocity Invariant:** For every ground gait (`anim_move_slow`, `anim_move_fast`), sample world-space foot trajectories at `60 Hz` and assert `mean(d(foot_forward)/dt) < 0` while `foot_z <= ground_contact_eps` (stance pushes backward against ground) and `mean(d(foot_forward)/dt) > 0` during aerial swing (`foot_z > ground_contact_eps`), **mathematically blocking backwards moonwalk animations**.
   * **Avian Wing Biomechanics Invariant:** Assert asymmetric wingtip scoop path, recovery-upstroke wrist fold (`upstroke_span <= 0.72 * downstroke_span`), wrist pronation/supination pitch delta (`>= 18°`), and chord-wise `WingPrimary*` aero-flex phase lag.
   * **60-Frame Dynamic Saddle/Body/Rider Zero-Clipping Invariant:** Sweep all 60 frames of all 4 clips and assert `0` `Mount_Body` penetrations through `Mount_Tack` girth/pad/skirts and `0` rider/garment penetrations.
3. **Multi-Angle `60 FPS` `.mp4` Animation Videos → `asset-step-auditor` → HUMAN GATE C (`STOP`):**
   * Render `60 FPS` `4× MSAA` Vulkan Forward+ `.mp4` videos from **4 camera angles** (`True Side Profile`, `Front 3/4`, `Rear 3/4`, `Close-Up Saddle/Wings`, bare & with clothed rider) for **every animation clip on every model**.
   * Earn independent `asset-step-auditor` `.mp4` video critique against Gate A movement references, then **STOP for Human Gate C Animation Video Approval**.

---

## 5. Godot Post-Import, `.tres` Schema & Headless Fit-Test
* **`res://tools/anime_import_postprocess.gd`:** For modular hair `.glb` files only: it runs `HairRigHelper.configure_hair_module_instance()` for the scalp, bangs or back slot. Never assign it to garments, mounts or props.
* **`.tres` Wardrobe & Mount Schema (`GarmentData` / `HairModuleData` / `MountData`):**
  * Wardrobe (`GarmentData`): `id: StringName`, `slot: Enum`, `scene_path: String`, `hidden_body_zones: int` (bitmask `0..127`), `active_cloth_chains: PackedStringArray` (always bilateral left/right pairs; up to 11 chains / `22 <= 28` joints), `armor_weight_class: Enum (LIGHT, MEDIUM, HEAVY)`, `fabric_class: FabricMaterialClass (0..5: SILK_POPLIN, ROYAL_BROCADE, PLUSH_VELVET_DRAPE, SUPPLE_LEATHER, FORGED_PLATE_METAL, GLASS_ORGANZA_LACE)`, `default_palette: PackedColorArray` (3 colors).
  * **Neutral Couture Atlases (`res://assets/characters/garments/textures/`):** All 5 `2048×2048` linear lossless textures (`tex_couture_filigree_lace_rgba.png`, `tex_couture_ilm_ao_rgba.png`, `tex_couture_brocade_normal.png`, `tex_couture_drape_normal.png`, `tex_couture_drape_ao.png`) MUST contain zero hardcoded diffuse colors so all pieces remain 100% 3-channel player-recolorable (`wardrobe_item_palettes[item_id]`) across both `anime_toon_uber.gdshader` and `anime_cloth_translucent.gdshader`.
  * Mounts (`MountData`): `id: StringName`, `domain: Enum (GROUND, SKY)`, `tier: Enum (CORE, MASTER_SOVEREIGN)`, `wingspan_m: float`, `ignores_heavy_armor_penalty: bool` (true for `Horse`, `Lion`, `Wyvern` and `Dragon`).
* **Headless Fit, Morph & Flight Validators (`res://tools/headless_fit_test.gd`; `res://tools/headless_flight_test.gd` is planned for Milestone 9 and does not exist yet):**
  * `headless_fit_test.gd` instantiates `base_princess.glb` + target hair/garment, sweeps extreme BlendShape combinations (`Min/Max Bust, Waist, Hips, Face, Height 1.48 m & 1.78 m`) across test poses (`A-Pose`, `Mounted Straddle`, `Side-Saddle`, `Lance Charge`), checks for NaN transforms, missing bones, and unculled inner-skin ray intersections, and renders contact sheets for visual parity inspection against `docs/reference_art/`.
  * `headless_flight_test.gd` will simulate 8 active Sky-Division racers (`Pegasus`, `Griffin`, `Wyvern`, `Dragon`) with varied-height riders (`1.48 m – 1.78 m`) along 3D `Curve3D` Wind Roads and extreme bank/dive turns, asserting zero NaNs, terrain and arch wing-tuck clearance, wingspan camera framing bounds, and strict Ground vs. Sky race-unlock gating.